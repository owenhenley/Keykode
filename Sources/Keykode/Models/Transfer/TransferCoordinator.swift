import Foundation

struct TransferPlan {
    let source: DriveInfo
    let destinations: [DriveInfo]
    let scan: SourceScan
    let collapseFolderStructure: Bool
    let verificationMode: VerificationMode
    let createASCMHL: Bool
    let startedAt: Date
    let cancellation: TransferCancellation

    init(
        source: DriveInfo,
        destinations: [DriveInfo],
        scan: SourceScan,
        collapseFolderStructure: Bool,
        verificationMode: VerificationMode,
        createASCMHL: Bool,
        startedAt: Date,
        cancellation: TransferCancellation = TransferCancellation()
    ) {
        self.source = source
        self.destinations = destinations
        self.scan = scan
        self.collapseFolderStructure = collapseFolderStructure
        self.verificationMode = verificationMode
        self.createASCMHL = createASCMHL
        self.startedAt = startedAt
        self.cancellation = cancellation
    }
}

struct DestinationTransferResult {
    let drive: DriveInfo
    let progress: TransferProgress?
    let report: DestinationChecksumReport
    let error: Error?
}

struct TransferOutcome {
    let destinations: [DestinationTransferResult]
    let firstError: Error?
}

@MainActor
final class TransferCoordinator {
    private let copyEngine: CopyEngine
    private let checksumLogWriter: ChecksumLogWriter
    private let sealer: ASCMHLSealer
    private let now: () -> Date

    init(
        copyEngine: CopyEngine = CopyEngine(),
        checksumLogWriter: ChecksumLogWriter = ChecksumLogWriter(),
        sealer: ASCMHLSealer = ASCMHLSealer(),
        now: @escaping () -> Date = Date.init
    ) {
        self.copyEngine = copyEngine
        self.checksumLogWriter = checksumLogWriter
        self.sealer = sealer
        self.now = now
    }

    func run(
        plan: TransferPlan,
        onProgress: @escaping @MainActor (Int, TransferProgress) -> Void
    ) async -> TransferOutcome {
        var reports = TransferReportAccumulator(plan: plan)
        let files = plan.scan.files
        guard hasWork(plan) else {
            let error: TransferError = plan.scan.skipped.isEmpty
                ? .noFilesFound(plan.source.path)
                : .allFilesSkipped(plan.source.path, plan.scan.skipped.count)
            reports.markNoWork(error)
            return reports.outcome(progress: [:], firstError: error)
        }

        let progress = TransferProgressStore(
            destinations: plan.destinations,
            fileCount: files.count,
            totalBytes: files.reduce(Int64(0)) { $0 + $1.size },
            onProgress: onProgress
        )

        for (fileIndex, file) in files.enumerated() {
            if plan.cancellation.isCancelled {
                return recordCancellation(
                    fileIndex: fileIndex,
                    plan: plan,
                    progress: progress,
                    reports: &reports
                )
            }
            markFileStarted(fileIndex, progress: progress)
            switch await copyFile(file, plan: plan, progress: progress) {
            case .success(let hash):
                reports.recordVerified(file, hash: hash)
                markFileCopied(progress)
            case .failure(let error):
                if let transferError = error as? TransferError,
                   case .cancelled = transferError {
                    return recordCancellation(
                        fileIndex: fileIndex,
                        plan: plan,
                        progress: progress,
                        reports: &reports
                    )
                }
                return recordCopyFailure(
                    error,
                    file: file,
                    fileIndex: fileIndex,
                    plan: plan,
                    progress: progress,
                    reports: &reports
                )
            }
        }

        if plan.cancellation.isCancelled {
            return recordCancellation(
                fileIndex: files.count,
                plan: plan,
                progress: progress,
                reports: &reports
            )
        }

        let firstSealError = sealDestinations(plan: plan, progress: progress, reports: &reports)
        markCompletedDestinations(plan.destinations.indices, progress: progress, reports: reports)
        let firstLogError = writeFinalLogs(plan: plan, reports: &reports)
        return reports.outcome(
            progress: progress.snapshot(),
            firstError: firstLogError ?? firstSealError
        )
    }

    private func hasWork(_ plan: TransferPlan) -> Bool {
        !plan.scan.files.isEmpty ||
            (plan.source.isDirectory &&
             FileManager.default.fileExists(
                 atPath: plan.source.url.appendingPathComponent("ascmhl", isDirectory: true).path
             ))
    }

    private func markFileStarted(_ fileIndex: Int, progress: TransferProgressStore) {
        progress.updateAll {
            $0.currentFileIndex = fileIndex
            $0.state = .transferring
        }
    }

    private func markFileCopied(_ progress: TransferProgressStore) {
        progress.updateAll { $0.state = .transferring }
    }

    private func copyFile(
        _ file: FileInfo,
        plan: TransferPlan,
        progress: TransferProgressStore
    ) async -> Result<UInt64, Error> {
        let destinationURLs = plan.destinations.map { destination in
            let root = plan.source.isDirectory
                ? destination.url.appendingPathComponent(plan.source.name, isDirectory: true)
                : destination.url
            return root.appendingPathComponent(file.destinationRelativePath)
        }
        let progressUpdater = ProgressThrottler(destinationCount: plan.destinations.count) {
            [progress] wrote, verified, state in
            progress.add(wrote: wrote, verified: verified, state: state)
        }

        do {
            try createDestinationDirectories(destinationURLs, plan: plan)
            let configuredEngine = copyEngine
            let verificationMode = plan.verificationMode
            let cancellation = plan.cancellation
            let hash = try await Task.detached(priority: .userInitiated) {
                var engine = configuredEngine
                engine.mode = verificationMode
                return try engine.copyAndVerify(
                    source: file.url,
                    destinations: destinationURLs,
                    verificationStarted: progressUpdater.verificationStarted,
                    isCancelled: { cancellation.isCancelled },
                    progress: progressUpdater.receive
                )
            }.value
            progressUpdater.flush()
            return .success(hash)
        } catch {
            progressUpdater.flush()
            return .failure(error)
        }
    }

    private func createDestinationDirectories(_ fileURLs: [URL], plan: TransferPlan) throws {
        let roots = plan.destinations.map { destination in
            plan.source.isDirectory
                ? destination.url.appendingPathComponent(plan.source.name, isDirectory: true)
                : destination.url
        }
        for (index, root) in roots.enumerated() {
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                for relativeDirectory in plan.scan.directories {
                    try FileManager.default.createDirectory(
                        at: root.appendingPathComponent(relativeDirectory, isDirectory: true),
                        withIntermediateDirectories: true
                    )
                }
                try FileManager.default.createDirectory(
                    at: fileURLs[index].deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
            } catch {
                throw TransferError.ioError(
                    path: root.path,
                    operation: "create directory",
                    reason: error.localizedDescription
                )
            }
        }
    }

    private func recordCancellation(
        fileIndex: Int,
        plan: TransferPlan,
        progress: TransferProgressStore,
        reports: inout TransferReportAccumulator
    ) -> TransferOutcome {
        reports.recordCancellation(remainingFiles: Array(plan.scan.files.dropFirst(fileIndex)))
        progress.updateAll { $0.state = .cancelled }
        let reason = "Cancelled by user"
        writeFailureLogs(
            plan: plan,
            finishedAt: now(),
            reasons: Array(repeating: reason, count: plan.destinations.count),
            reports: reports
        )
        return reports.outcome(progress: progress.snapshot(), firstError: TransferError.cancelled)
    }

    private func recordCopyFailure(
        _ error: Error,
        file: FileInfo,
        fileIndex: Int,
        plan: TransferPlan,
        progress: TransferProgressStore,
        reports: inout TransferReportAccumulator
    ) -> TransferOutcome {
        let failedDestination = destinationIndex(for: error, destinations: plan.destinations)
        let remainingFiles = Array(plan.scan.files.dropFirst(fileIndex + 1))
        let finishedAt = now()
        let reasons = reports.recordCopyFailure(
            file: file,
            remainingFiles: remainingFiles,
            error: error,
            failedDestination: failedDestination
        )
        progress.updateAll { $0.state = .failed }
        writeFailureLogs(plan: plan, finishedAt: finishedAt, reasons: reasons, reports: reports)
        return reports.outcome(progress: progress.snapshot(), firstError: error)
    }

    private func writeFailureLogs(
        plan: TransferPlan,
        finishedAt: Date,
        reasons: [String],
        reports: TransferReportAccumulator
    ) {
        for index in plan.destinations.indices {
            let report = reports.report(at: index)
            try? checksumLogWriter.write(
                source: plan.source,
                destination: plan.destinations[index],
                startedAt: plan.startedAt,
                finishedAt: finishedAt,
                collapseFolderStructure: plan.collapseFolderStructure,
                verificationMode: plan.verificationMode,
                report: report,
                skipped: plan.scan.skipped,
                totalFiles: plan.scan.files.count,
                totalBytes: plan.scan.files.reduce(Int64(0)) { $0 + $1.size },
                ascMHLStatus: report.ascMHLStatus ?? "not created (transfer failed)",
                ascMHLNote: report.ascMHLNote,
                success: false,
                errorMessage: reasons[index]
            )
        }
    }

    private func sealDestinations(
        plan: TransferPlan,
        progress: TransferProgressStore,
        reports: inout TransferReportAccumulator
    ) -> Error? {
        guard plan.source.isDirectory else { return nil }
        var firstError: Error?

        for index in plan.destinations.indices {
            progress.update(index: index) { $0.state = .verifying }
            do {
                let destinationRoot = plan.destinations[index].url
                    .appendingPathComponent(plan.source.name, isDirectory: true)
                try FileManager.default.createDirectory(
                    at: destinationRoot,
                    withIntermediateDirectories: true
                )
                let copiedHistory = try sealer.copyHistory(
                    from: plan.source.url,
                    to: destinationRoot,
                    collapsed: plan.collapseFolderStructure
                )
                reports.recordHistoryCopied(copiedHistory, at: index)

                if plan.createASCMHL {
                    let result = try sealer.seal(
                        folderURL: destinationRoot,
                        sourceName: plan.source.name,
                        files: reports.report(at: index).verified,
                        directories: plan.scan.directories,
                        createdAt: now(),
                        hostname: ProcessInfo.processInfo.hostName,
                        toolVersion: ASCMHLGenerator.appVersion
                    )
                    reports.recordSealSuccess(result, at: index)
                }
            } catch {
                reports.recordSealFailure(error, at: index)
                progress.update(index: index) { $0.state = .failed }
                if firstError == nil {
                    firstError = error
                }
            }
        }
        return firstError
    }

    private func markCompletedDestinations(
        _ indices: Range<Int>,
        progress: TransferProgressStore,
        reports: TransferReportAccumulator
    ) {
        for index in indices where !reports.hasSealError(at: index) {
            progress.update(index: index) { $0.state = .completed }
        }
    }

    private func writeFinalLogs(
        plan: TransferPlan,
        reports: inout TransferReportAccumulator
    ) -> Error? {
        let finishedAt = now()
        var firstError: Error?
        for index in plan.destinations.indices {
            let report = reports.report(at: index)
            do {
                try checksumLogWriter.write(
                    source: plan.source,
                    destination: plan.destinations[index],
                    startedAt: plan.startedAt,
                    finishedAt: finishedAt,
                    collapseFolderStructure: plan.collapseFolderStructure,
                    verificationMode: plan.verificationMode,
                    report: report,
                    skipped: plan.scan.skipped,
                    totalFiles: plan.scan.files.count,
                    totalBytes: plan.scan.files.reduce(Int64(0)) { $0 + $1.size },
                    ascMHLStatus: report.ascMHLStatus ?? "off",
                    ascMHLNote: report.ascMHLNote,
                    success: !reports.hasSealError(at: index),
                    errorMessage: report.ascMHLError
                )
            } catch {
                reports.recordLogFailure(error, at: index)
                if firstError == nil {
                    firstError = error
                }
            }
        }
        return firstError
    }

    private func destinationIndex(for error: Error, destinations: [DriveInfo]) -> Int? {
        let errorPath: String
        switch error as? TransferError {
        case .ioError(let path, _, _), .destinationSizeMismatch(let path, _, _):
            errorPath = path
        case .destinationChecksumMismatch(let path, _, _):
            errorPath = path
        default:
            return nil
        }

        return destinations.firstIndex { destination in
            errorPath == destination.url.path || errorPath.hasPrefix(destination.url.path + "/")
        }
    }
}

@MainActor
private final class TransferProgressStore {
    private var progress: [Int: TransferProgress] = [:]
    private let onProgress: @MainActor (Int, TransferProgress) -> Void

    init(
        destinations: [DriveInfo],
        fileCount: Int,
        totalBytes: Int64,
        onProgress: @escaping @MainActor (Int, TransferProgress) -> Void
    ) {
        self.onProgress = onProgress
        for index in destinations.indices {
            progress[index] = TransferProgress(
                totalFiles: fileCount,
                currentFileIndex: 0,
                transferBytes: 0,
                totalBytes: totalBytes,
                verificationBytes: 0,
                state: .transferring
            )
            if let value = progress[index] {
                onProgress(index, value)
            }
        }
    }

    func update(index: Int, _ modify: (inout TransferProgress) -> Void) {
        guard var value = progress[index] else { return }
        modify(&value)
        progress[index] = value
        onProgress(index, value)
    }

    func updateAll(_ modify: (inout TransferProgress) -> Void) {
        for index in progress.keys.sorted() {
            update(index: index, modify)
        }
    }

    func add(wrote: Int64, verified: [Int64], state: TransferState?) {
        for index in progress.keys.sorted() {
            update(index: index) {
                $0.transferBytes += wrote
                $0.verificationBytes += verified[index]
                if let state {
                    $0.state = state
                }
            }
        }
    }

    func snapshot() -> [Int: TransferProgress] {
        progress
    }
}
