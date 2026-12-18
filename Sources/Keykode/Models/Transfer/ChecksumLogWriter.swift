import Foundation

struct ChecksumLogWriter {
    private let writeContents: (String, URL) throws -> Void

    init(
        writeContents: @escaping (String, URL) throws -> Void = { contents, url in
            try Data(contents.utf8).write(to: url, options: .atomic)
        }
    ) {
        self.writeContents = writeContents
    }

    func write(
        source: DriveInfo,
        destination: DriveInfo,
        startedAt: Date,
        finishedAt: Date,
        collapseFolderStructure: Bool,
        verificationMode: VerificationMode,
        report: DestinationChecksumReport,
        skipped: [SkippedFileInfo],
        totalFiles: Int,
        totalBytes: Int64,
        ascMHLStatus: String,
        ascMHLNote: String?,
        success: Bool,
        errorMessage: String?
    ) throws {
        let logFile = destination.url.appendingPathComponent(
            ChecksumLog.logFileName(sourceName: source.name, date: startedAt, success: success)
        )
        guard !isDescendant(logFile, of: source.url) else {
            throw TransferError.logWriteFailed(logFile.path)
        }

        let contents = ChecksumLog.render(
            sourcePath: source.path,
            destinationPath: destination.path,
            startedAt: startedAt,
            finishedAt: finishedAt,
            success: success,
            collapseFolderStructure: collapseFolderStructure,
            verificationMode: verificationMode,
            ascMHL: ascMHLStatus,
            ascMHLNote: ascMHLNote,
            historyCopied: report.historyCopied,
            verified: report.verified,
            failed: report.failed,
            notTransferred: report.notTransferred,
            skipped: skipped,
            totalFiles: totalFiles,
            totalBytes: totalBytes,
            errorMessage: errorMessage
        )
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
