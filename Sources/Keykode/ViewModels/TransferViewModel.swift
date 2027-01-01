import AppKit
import Combine
import Foundation

@MainActor
final class TransferViewModel: ObservableObject {
    static let maxSources = 5
    static let maxDestinations = 5

    let settings: AppSettings

    @Published var sourceDrives: [DriveInfo] = []
    @Published var destinationDrives: [DriveInfo] = []
    @Published var mountedDrives: [DriveInfo] = []
    @Published var isTransferring = false
    @Published var showError = false
    @Published var errorMessage = ""
    @Published var showingSettings = false
    @Published var showingCancelConfirmation = false
    @Published var transferProgress: [Int: TransferProgress] = [:]
    @Published var lastTransferCompletion: TransferCompletionSummary?
    @Published private(set) var estimatedTimeRemaining: TimeInterval?

    private let sourceScanner = SourceScanner()
    private let preflight = TransferPreflight()
    private let coordinator: TransferCoordinator
    private let now: () -> Date
    private let ejectVolume: @MainActor (URL) -> Void
    private var timeEstimator = TransferTimeEstimator()
    private var transferCancellation: TransferCancellation?
    private var cancellationWasManual = false

    init(
        settings: AppSettings = .shared,
        copyEngine: CopyEngine? = nil,
        logWriter: @escaping (String, URL) throws -> Void = { contents, url in
            try Data(contents.utf8).write(to: url, options: .atomic)
        },
        logHistoryStore: any TransferLogHistoryStoring = TransferLogHistoryStore(),
        now: @escaping () -> Date = Date.init,
        initialEstimatedTimeRemaining: TimeInterval? = nil,
        ejectVolume: @escaping @MainActor (URL) -> Void = {
            try? NSWorkspace.shared.unmountAndEjectDevice(at: $0)
        }
    ) {
        self.settings = settings
        self.now = now
        self.ejectVolume = ejectVolume
        _estimatedTimeRemaining = Published(initialValue: initialEstimatedTimeRemaining)
        let history = logHistoryStore
        coordinator = TransferCoordinator(
            copyEngine: copyEngine ?? CopyEngine(),
            checksumLogWriter: ChecksumLogWriter(
                writeContents: logWriter,
                recordHistory: { contents, fileName in
                    history.record(contents: contents, originalFileName: fileName)
                }
            ),
            now: now
        )
    }

    /// Convenience access to the first source for single-source callers.
    var sourceDrive: DriveInfo? {
        get { sourceDrives.first }
        set {
            if let newValue {
                sourceDrives = [newValue]
            } else {
                sourceDrives = []
            }
        }
    }

    var canTransfer: Bool {
        !sourceDrives.isEmpty && !destinationDrives.isEmpty
    }

    var availableMountedDrives: [DriveInfo] {
        mountedDrives.filter { drive in
            !sourceDrives.contains(where: { $0.path == drive.path }) &&
                !destinationDrives.contains(where: { $0.path == drive.path })
        }
    }

    func startTransfer() {
        Task {
            await runTransfer()
        }
    }

    func runTransfer() async {
        let activeSources = sourceDrives
        guard !activeSources.isEmpty else {
            showError("No source selected")
            return
        }

        let activeDestinations = destinationDrives
        guard !activeDestinations.isEmpty else {
            showError("No destination selected")
            return
        }

        for source in activeSources {
            do {
                try preflight.validate(source: source, destinations: activeDestinations)
            } catch {
                showError(error.localizedDescription)
                return
            }
        }

        let configuredLayout = settings.folderLayoutMode
        let effectiveLayout: FolderLayoutMode =
            activeSources.count > 1 && configuredLayout == .collapsedToDestination
            ? .collapsedToSourceFolder
            : configuredLayout
        let scanOptions = ScanOptions(
            ignoredExtensions: settings.effectiveIgnoredExtensions,
            folderLayoutMode: effectiveLayout
        )
        let verificationMode = settings.verificationMode
        let startedAt = now()
        isTransferring = true
        showingCancelConfirmation = false
        lastTransferCompletion = nil
        transferProgress.removeAll()
        estimatedTimeRemaining = nil
        timeEstimator.reset()
        timeEstimator.record(fraction: 0, at: startedAt)
        let cancellation = TransferCancellation()
        transferCancellation = cancellation
        cancellationWasManual = false
        var transferSucceeded = true
        var failureOutcome: TransferCompletionSummary.Outcome?
        var totalFileCount = 0
        var totalByteCount: Int64 = 0
        let destinationCount = activeDestinations.count
        let sourceFolderNames = UniqueSourceFolderNamer.uniqueNames(for: activeSources.map(\.name))

        for (sourceIndex, source) in activeSources.enumerated() {
            if cancellation.isCancelled {
                markRemainingPairs(
                    state: .cancelled,
                    startingAtSource: sourceIndex,
                    sourceCount: activeSources.count,
                    destinationCount: destinationCount
                )
                transferSucceeded = false
                failureOutcome = .cancelled(manually: cancellationWasManual)
                break
            }
            let offset = sourceIndex * destinationCount
            do {
                let scan = try sourceScanner.scan(source.url, options: scanOptions)
                totalFileCount += scan.files.count
                totalByteCount += scan.files.reduce(Int64(0)) { $0 + $1.size }
                let planSource = DriveInfo(
                    name: sourceFolderNames[sourceIndex],
                    path: source.path,
                    size: source.size,
                    url: source.url,
                    isDirectory: source.isDirectory,
                    isVolume: source.isVolume,
                    totalSize: source.totalSize,
                    availableSize: source.availableSize
                )
                let plan = TransferPlan(
                    source: planSource,
                    destinations: activeDestinations,
                    scan: scan,
                    folderLayoutMode: effectiveLayout,
                    verificationMode: verificationMode,
                    writeLogToDestination: settings.writeTransferLogToDestination,
                    startedAt: startedAt,
                    cancellation: cancellation
                )
                let outcome = await coordinator.run(plan: plan) { [weak self] destinationIndex, progress in
                    guard let self else { return }
                    self.transferProgress[offset + destinationIndex] = progress
                    let sampleDate = self.now()
                    self.timeEstimator.record(
                        fraction: TransferTimeEstimator.workFraction(self.transferProgress),
                        at: sampleDate
                    )
                    self.estimatedTimeRemaining = self.timeEstimator.remaining(at: sampleDate)
                }

                for (destinationIndex, result) in outcome.destinations.enumerated() {
                    if let progress = result.progress {
                        transferProgress[offset + destinationIndex] = progress
                    }
                }
                if let error = outcome.firstError {
                    transferSucceeded = false
                    if isCancellation(error) {
                        failureOutcome = .cancelled(manually: cancellationWasManual)
                        markIncompleteTransfersCancelled()
                        markRemainingPairs(
                            state: .cancelled,
                            startingAtSource: sourceIndex + 1,
                            sourceCount: activeSources.count,
                            destinationCount: destinationCount
                        )
                    } else {
                        failureOutcome = .failed(error.localizedDescription)
                        markIncompleteTransfersFailed()
                        markRemainingPairs(
                            state: .failed,
                            startingAtSource: sourceIndex + 1,
                            sourceCount: activeSources.count,
                            destinationCount: destinationCount
                        )
                        showError(error.localizedDescription)
                    }
                    break
                }
            } catch {
                transferSucceeded = false
                if isCancellation(error) {
                    failureOutcome = .cancelled(manually: cancellationWasManual)
                    markIncompleteTransfersCancelled()
                    markRemainingPairs(
                        state: .cancelled,
                        startingAtSource: sourceIndex + 1,
                        sourceCount: activeSources.count,
                        destinationCount: destinationCount
                    )
                } else {
                    failureOutcome = .failed(error.localizedDescription)
                    markIncompleteTransfersFailed()
                    markRemainingPairs(
                        state: .failed,
                        startingAtSource: sourceIndex + 1,
                        sourceCount: activeSources.count,
                        destinationCount: destinationCount
                    )
                    showError(error.localizedDescription)
                }
                break
            }
        }
        isTransferring = false
        showingCancelConfirmation = false
        estimatedTimeRemaining = nil
        timeEstimator.reset()
        transferCancellation = nil
        if transferSucceeded, settings.ejectSourceWhenTransferCompleted {
            for source in activeSources where source.isVolume {
                ejectVolume(source.url)
            }
        }
        lastTransferCompletion = TransferCompletionSummary(
            outcome: transferSucceeded
                ? .completed
                : (failureOutcome ?? .failed("Transfer failed")),
            sourceNames: activeSources.map(\.name),
            destinationNames: activeDestinations.map(\.name),
            fileCount: totalFileCount,
            byteCount: totalByteCount
        )
    }

    func cancelTransfer(manually: Bool = true) {
        if manually {
            cancellationWasManual = true
        }
        transferCancellation?.cancel()
        showingCancelConfirmation = false
    }

    func handleUnmountedVolume(at url: URL) {
        let path = url.standardizedFileURL.path
        let originalSources = sourceDrives.count
        sourceDrives.removeAll { drive in
            drive.path == path || drive.url.standardizedFileURL.path == path
        }
        let originalDestinations = destinationDrives.count
        destinationDrives.removeAll { drive in
            drive.path == path || drive.url.standardizedFileURL.path == path
        }
        if sourceDrives.count != originalSources || destinationDrives.count != originalDestinations {
            transferProgress.removeAll()
        }
    }

    func addSources(_ drives: [DriveInfo]) {
        var addedDrive = false
        for drive in drives {
            guard sourceDrives.count < Self.maxSources else { break }
            guard !sourceDrives.contains(where: { $0.path == drive.path }) else { continue }
            sourceDrives.append(drive)
            addedDrive = true
        }
        if addedDrive {
            transferProgress.removeAll()
        }
    }

    func removeSource(at index: Int) {
        guard sourceDrives.indices.contains(index) else { return }
        sourceDrives.remove(at: index)
        transferProgress.removeAll()
    }

    func addDestinations(_ drives: [DriveInfo]) {
        var addedDrive = false
        for drive in drives {
            guard destinationDrives.count < Self.maxDestinations else { break }
            guard !destinationDrives.contains(where: { $0.path == drive.path }) else { continue }
            destinationDrives.append(drive)
            addedDrive = true
        }

        if addedDrive {
            transferProgress.removeAll()
        }
    }

    func removeDestination(at index: Int) {
        guard destinationDrives.indices.contains(index) else { return }
        destinationDrives.remove(at: index)
        transferProgress.removeAll()
    }

    private func markRemainingPairs(
        state: TransferState,
        startingAtSource startSource: Int,
        sourceCount: Int,
        destinationCount: Int
    ) {
        guard startSource < sourceCount, destinationCount > 0 else { return }
        for sourceIndex in startSource..<sourceCount {
            for destinationIndex in 0..<destinationCount {
                let index = sourceIndex * destinationCount + destinationIndex
                guard transferProgress[index] == nil else { continue }
                transferProgress[index] = TransferProgress(
                    totalFiles: 0,
                    currentFileIndex: 0,
                    transferBytes: 0,
                    totalBytes: 0,
                    verificationBytes: 0,
                    state: state
                )
            }
        }
    }

    private func markIncompleteTransfersFailed() {
        for index in Array(transferProgress.keys) where transferProgress[index]?.state != .completed {
            transferProgress[index]?.state = .failed
        }
    }

    private func markIncompleteTransfersCancelled() {
        for index in Array(transferProgress.keys) where transferProgress[index]?.state != .completed {
            transferProgress[index]?.state = .cancelled
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        guard let transferError = error as? TransferError,
              case .cancelled = transferError else {
            return false
        }
        return true
    }

    private func showError(_ message: String) {
        errorMessage = message
        showError = true
    }
}
