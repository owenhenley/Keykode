struct TransferReportAccumulator {
    private let destinations: [DriveInfo]
    private(set) var reports: [DestinationChecksumReport]
    private(set) var errors: [Error?]

    init(plan: TransferPlan) {
        destinations = plan.destinations
        reports = Array(repeating: DestinationChecksumReport(), count: plan.destinations.count)
        errors = Array(repeating: nil, count: plan.destinations.count)
        for index in plan.destinations.indices {
            reports[index].ascMHLStatus = Self.ascMHLStatus(
                createASCMHL: plan.createASCMHL,
                isDirectorySource: plan.source.isDirectory
            )
            if plan.createASCMHL, plan.source.isDirectory, plan.collapseFolderStructure {
                reports[index].ascMHLNote = "ASC MHL history not carried (collapsed layout)"
            }
        }
    }

    func report(at index: Int) -> DestinationChecksumReport {
        reports[index]
    }

    func hasSealError(at index: Int) -> Bool {
        reports[index].ascMHLError != nil
    }

    mutating func markNoWork(_ error: Error) {
        errors = Array(repeating: error, count: destinations.count)
    }

    mutating func recordVerified(_ file: FileInfo, hash: UInt64) {
        for index in destinations.indices {
            reports[index].verified.append(
                VerifiedChecksumFile(
                    hash: hash,
                    size: file.size,
                    sourceRelativePath: file.relativePath,
                    destinationRelativePath: file.destinationRelativePath
                )
            )
        }
    }

    mutating func recordCopyFailure(
        file: FileInfo,
        remainingFiles: [FileInfo],
        error: Error,
        failedDestination: Int?
    ) -> [String] {
        var reasons: [String] = []
        for index in destinations.indices {
            let reason = copyFailureReason(error, index: index, failedDestination: failedDestination)
            reports[index].failed.append(
                FailedChecksumFile(
                    sourceRelativePath: file.relativePath,
                    destinationRelativePath: file.destinationRelativePath,
                    reason: reason,
                    sourceHash: nil,
                    destinationHash: nil
                )
            )
            reports[index].notTransferred = remainingFiles
            errors[index] = failedDestination == nil || index == failedDestination
                ? error
                : TransferError.ioError(
                    path: destinations[index].path,
                    operation: "copy",
                    reason: "cancelled: another destination failed"
                )
            reasons.append(reason)
        }
        return reasons
    }

    mutating func recordCancellation(remainingFiles: [FileInfo]) {
        for index in destinations.indices {
            reports[index].notTransferred = remainingFiles
            if reports[index].ascMHLStatus != "off" {
                reports[index].ascMHLStatus = "not created (transfer cancelled)"
            }
            errors[index] = TransferError.cancelled
        }
    }

    mutating func recordHistoryCopied(_ paths: [String], at index: Int) {
        reports[index].historyCopied = paths
    }

    mutating func recordSealSuccess(_ result: ASCMHLSealResult, at index: Int) {
        reports[index].ascMHLStatus = result.status
        if let note = result.note {
            reports[index].ascMHLNote = note
        }
    }

    mutating func recordSealFailure(_ error: Error, at index: Int) {
        reports[index].ascMHLStatus = "not created (transfer failed)"
        reports[index].ascMHLError = error.localizedDescription
        errors[index] = error
    }

    mutating func recordLogFailure(_ error: Error, at index: Int) {
        if errors[index] == nil {
            errors[index] = error
        }
    }

    func outcome(progress: [Int: TransferProgress], firstError: Error?) -> TransferOutcome {
        TransferOutcome(
            destinations: destinations.indices.map { index in
                DestinationTransferResult(
                    drive: destinations[index],
                    progress: progress[index],
                    report: reports[index],
                    error: errors[index]
                )
            },
            firstError: firstError
        )
    }

    private func copyFailureReason(
        _ error: Error,
        index: Int,
        failedDestination: Int?
    ) -> String {
        guard let failedDestination else { return error.localizedDescription }
        return index == failedDestination
            ? error.localizedDescription
            : "cancelled: another destination failed"
    }

    private static func ascMHLStatus(createASCMHL: Bool, isDirectorySource: Bool) -> String {
        guard createASCMHL else { return "off" }
        return isDirectorySource ? "not created (transfer failed)" : "not created (single-file source)"
    }
}
