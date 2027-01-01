import Foundation
import Testing
@testable import Keykode

@Suite
struct TransferLogHistoryStoreTests {
    @Test func recordsLogsAndLoadsNewestFirstWithParsedMetadata() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let store = TransferLogHistoryStore(
            directory: temporaryDirectory.url.appendingPathComponent("Transfer Logs", isDirectory: true)
        )
        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_100_000)
        let olderContents = renderedLog(
            sourcePath: "/Volumes/Card A",
            destinationPath: "/Volumes/Backup 1",
            startedAt: olderDate,
            success: true,
            filesVerified: 2,
            totalFiles: 2
        )
        let newerContents = renderedLog(
            sourcePath: "/Volumes/Card B",
            destinationPath: "/Volumes/Backup 2",
            startedAt: newerDate,
            success: false,
            filesVerified: 0,
            totalFiles: 1
        )

        store.record(contents: olderContents, originalFileName: "Keykode_Card A_1_success.log")
        store.record(contents: newerContents, originalFileName: "Keykode_Card B_2_failure.log")

        let entries = store.loadEntries()
        #expect(entries.count == 2)
        let newest = try #require(entries.first)
        #expect(newest.result == .failure)
        #expect(newest.sourceName == "Card B")
        #expect(newest.destinationName == "Backup 2")
        #expect(newest.startedAt == newerDate)
        #expect(newest.finishedAt == newerDate.addingTimeInterval(5))
        #expect(newest.filesVerified == 0)
        #expect(newest.totalFiles == 1)
        #expect(newest.contents == newerContents)

        let oldest = try #require(entries.last)
        #expect(oldest.result == .success)
        #expect(oldest.sourceName == "Card A")
        #expect(oldest.destinationName == "Backup 1")
        #expect(oldest.filesVerified == 2)
        #expect(oldest.totalFiles == 2)
    }

    @Test func duplicateOriginalFileNamesGetUniqueLocalCopies() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let store = TransferLogHistoryStore(
            directory: temporaryDirectory.url.appendingPathComponent("Transfer Logs", isDirectory: true)
        )
        let contents = renderedLog(
            sourcePath: "/Volumes/Card",
            destinationPath: "/Volumes/Backup",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            success: true,
            filesVerified: 1,
            totalFiles: 1
        )

        store.record(contents: contents, originalFileName: "Keykode_Card.log")
        store.record(contents: contents, originalFileName: "Keykode_Card.log")

        let entries = store.loadEntries()
        #expect(entries.map(\.fileName).sorted() == ["Keykode_Card-2.log", "Keykode_Card.log"])
    }

    @Test func missingDirectoryAndInvalidFilesYieldNoEntries() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let directory = temporaryDirectory.url.appendingPathComponent("Missing Logs", isDirectory: true)
        let store = TransferLogHistoryStore(directory: directory)
        #expect(store.loadEntries().isEmpty)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not a log".utf8).write(to: directory.appendingPathComponent("invalid.log"))
        try Data("ignored".utf8).write(to: directory.appendingPathComponent("ignored.txt"))
        #expect(store.loadEntries().isEmpty)
    }

    private func renderedLog(
        sourcePath: String,
        destinationPath: String,
        startedAt: Date,
        success: Bool,
        filesVerified: Int,
        totalFiles: Int
    ) -> String {
        let verified = (0..<filesVerified).map { index in
            VerifiedChecksumFile(
                hash: UInt64(index + 1),
                size: 10,
                sourceRelativePath: "clip\(index).mov",
                destinationRelativePath: "clip\(index).mov"
            )
        }
        let failed: [FailedChecksumFile] = success ? [] : [
            FailedChecksumFile(
                sourceRelativePath: "clip.mov",
                destinationRelativePath: "clip.mov",
                reason: "Disk full",
                sourceHash: nil,
                destinationHash: nil
            )
        ]
        return ChecksumLog.render(
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            startedAt: startedAt,
            finishedAt: startedAt.addingTimeInterval(5),
            success: success,
            folderLayoutMode: .original,
            verificationMode: .source,
            verified: verified,
            failed: failed,
            notTransferred: [],
            skipped: [],
            totalFiles: totalFiles,
            totalBytes: Int64(totalFiles * 10),
            errorMessage: success ? nil : "Disk full"
        )
    }
}
