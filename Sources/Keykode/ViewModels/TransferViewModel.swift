import Combine
import Foundation

@MainActor
final class TransferViewModel: ObservableObject {
    static let maxDestinations = 3

    let settings: AppSettings

    @Published var sourceDrive: DriveInfo?
    @Published var destinationDrives: [DriveInfo] = []
    @Published var isTransferring = false
    @Published var showError = false
    @Published var errorMessage = ""
    @Published var showingSettings = false
    @Published var showingCancelConfirmation = false
    @Published var transferProgress: [Int: TransferProgress] = [:]
    @Published private(set) var estimatedTimeRemaining: TimeInterval?

    private let sourceScanner = SourceScanner()
    private let preflight = TransferPreflight()
    private let coordinator: TransferCoordinator
    private let now: () -> Date
    private var timeEstimator = TransferTimeEstimator()
    private var transferCancellation: TransferCancellation?

    init(
        settings: AppSettings = .shared,
        copyEngine: CopyEngine? = nil,
        logWriter: @escaping (String, URL) throws -> Void = { contents, url in
            try Data(contents.utf8).write(to: url, options: .atomic)
        },
        now: @escaping () -> Date = Date.init,
        initialEstimatedTimeRemaining: TimeInterval? = nil
    ) {
        self.settings = settings
        self.now = now
        _estimatedTimeRemaining = Published(initialValue: initialEstimatedTimeRemaining)
        coordinator = TransferCoordinator(
            copyEngine: copyEngine ?? CopyEngine(),
            checksumLogWriter: ChecksumLogWriter(writeContents: logWriter),
            now: now
        )
    }

    var canTransfer: Bool {
        sourceDrive != nil && !destinationDrives.isEmpty
    }

    func startTransfer() {
        Task {
            await runTransfer()
        }
    }

    func runTransfer() async {
        guard let source = sourceDrive else {
            showError("No source selected")
            return
        }

        let activeDestinations = destinationDrives
        guard !activeDestinations.isEmpty else {
            showError("No destination selected")
            return
        }

        do {
            try preflight.validate(source: source, destinations: activeDestinations)
        } catch {
            showError(error.localizedDescription)
            return
        }

        let scanOptions = ScanOptions(
            ignoredExtensions: settings.ignoredExtensions,
            collapseFolderStructure: settings.collapseFolderStructure
        )
        let verificationMode = settings.verificationMode
        let createASCMHL = settings.createASCMHL
        let startedAt = now()
        isTransferring = true
        showingCancelConfirmation = false
        transferProgress.removeAll()
        estimatedTimeRemaining = nil
        timeEstimator.reset()
        timeEstimator.record(fraction: 0, at: startedAt)
        let cancellation = TransferCancellation()
        transferCancellation = cancellation

        do {
            let scan = try sourceScanner.scan(source.url, options: scanOptions)
            let plan = TransferPlan(
                source: source,
                destinations: activeDestinations,
                scan: scan,
                collapseFolderStructure: scanOptions.collapseFolderStructure,
                verificationMode: verificationMode,
                createASCMHL: createASCMHL,
                startedAt: startedAt,
                cancellation: cancellation
            )
            let outcome = await coordinator.run(plan: plan) { [weak self] index, progress in
                guard let self else { return }
                self.transferProgress[index] = progress
                let sampleDate = self.now()
                self.timeEstimator.record(
                    fraction: TransferTimeEstimator.workFraction(self.transferProgress),
                    at: sampleDate
                )
                self.estimatedTimeRemaining = self.timeEstimator.remaining(at: sampleDate)
            }

            for (index, result) in outcome.destinations.enumerated() {
                if let progress = result.progress {
                    transferProgress[index] = progress
                }
            }
            if let error = outcome.firstError {
                if isCancellation(error) {
                    markIncompleteTransfersCancelled()
                } else {
                    markIncompleteTransfersFailed()
                    showError(error.localizedDescription)
                }
            }
        } catch {
            if isCancellation(error) {
                markIncompleteTransfersCancelled()
            } else {
                markIncompleteTransfersFailed()
                showError(error.localizedDescription)
            }
        }
        isTransferring = false
        showingCancelConfirmation = false
        estimatedTimeRemaining = nil
        timeEstimator.reset()
        transferCancellation = nil
    }

    func cancelTransfer() {
        transferCancellation?.cancel()
        showingCancelConfirmation = false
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

    func clearSource() {
        sourceDrive = nil
        transferProgress.removeAll()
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
