import Foundation

struct ChecksumLogWriter {
    private let writeContents: (String, URL) throws -> Void
    private let recordHistory: (String, String) -> Void

    init(
        writeContents: @escaping (String, URL) throws -> Void = { contents, url in
            try Data(contents.utf8).write(to: url, options: .atomic)
        },
        recordHistory: @escaping (String, String) -> Void = { _, _ in }
    ) {
        self.writeContents = writeContents
        self.recordHistory = recordHistory
    }

    func write(
        source: DriveInfo,
        destination: DriveInfo,
        startedAt: Date,
        finishedAt: Date,
        folderLayoutMode: FolderLayoutMode,
        verificationMode: VerificationMode,
        report: DestinationChecksumReport,
        skipped: [SkippedFileInfo],
        totalFiles: Int,
        totalBytes: Int64,
        success: Bool,
        errorMessage: String?,
        writeToDestination: Bool = true
    ) throws {
        let logFileName = ChecksumLog.logFileName(
            sourceName: source.name,
            date: startedAt,
            success: success
        )
        let logFile = destination.url.appendingPathComponent(logFileName)
        let contents = ChecksumLog.render(
            sourcePath: source.path,
            destinationPath: destination.path,
            startedAt: startedAt,
            finishedAt: finishedAt,
            success: success,
            folderLayoutMode: folderLayoutMode,
            verificationMode: verificationMode,
            verified: report.verified,
            failed: report.failed,
            notTransferred: report.notTransferred,
            skipped: skipped,
            totalFiles: totalFiles,
            totalBytes: totalBytes,
            errorMessage: errorMessage
        )

        recordHistory(contents, logFileName)
        guard writeToDestination else { return }
        guard !isDescendant(logFile, of: source.url) else {
            throw TransferError.logWriteFailed(logFile.path)
        }
        do {
            try writeContents(contents, logFile)
        } catch {
            throw TransferError.logWriteFailed(logFile.path)
        }
    }

    private func isDescendant(_ url: URL, of root: URL) -> Bool {
        let rootComponents = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let urlComponents = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        return urlComponents.starts(with: rootComponents)
    }
}
