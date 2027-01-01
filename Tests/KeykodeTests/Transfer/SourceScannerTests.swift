import Foundation
import Testing
@testable import Keykode

@Suite
struct SourceScannerTests {
    @Test func scansNestedFilesDirectoriesAndExcludesHiddenFiles() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)

        try createFile(Data("clip".utf8), at: source.appendingPathComponent("media/clip.mov"))
        try createFile(Data("notes".utf8), at: source.appendingPathComponent("media/notes.txt"))
        try createFile(Data("hidden".utf8), at: source.appendingPathComponent(".hidden"))

        let scan = try SourceScanner().scan(
            source,
            options: ScanOptions(ignoredExtensions: [], folderLayoutMode: .original)
        )

        #expect(scan.isDirectory)
        #expect(Set(scan.files.map(\.relativePath)) == ["media/clip.mov", "media/notes.txt"])
        #expect(Set(scan.directories) == ["media"])
        #expect(scan.skipped.isEmpty)
    }

    @Test func scansFolderContentsWithoutSpecialCaseForLegacyHistoryFiles() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)

        try createFile(Data("clip".utf8), at: source.appendingPathComponent("clip.mov"))
        try createFile(
            Data("history".utf8),
            at: source.appendingPathComponent("ascmhl/0001.mhl")
        )

        let scan = try SourceScanner().scan(
            source,
            options: ScanOptions(ignoredExtensions: [], folderLayoutMode: .original)
        )

        #expect(Set(scan.files.map(\.relativePath)) == ["clip.mov", "ascmhl/0001.mhl"])
        #expect(scan.directories == ["ascmhl"])
        #expect(scan.skipped.isEmpty)
    }

    @Test func appliesIgnoredExtensionAndVideoFiltersBeforeCollapseNaming() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)

        try createFile(Data("one".utf8), at: source.appendingPathComponent("A/clip.mov"))
        try createFile(Data("two".utf8), at: source.appendingPathComponent("B/clip.mov"))
        try createFile(Data("metadata".utf8), at: source.appendingPathComponent("A/clip.xml"))
        try createFile(Data("text".utf8), at: source.appendingPathComponent("A/readme.txt"))

        let scan = try SourceScanner().scan(
            source,
            options: ScanOptions(ignoredExtensions: ["xml"], folderLayoutMode: .collapsedToDestination)
        )

        #expect(scan.isDirectory)
        #expect(scan.directories.isEmpty)
        #expect(
            Dictionary(uniqueKeysWithValues: scan.files.map { ($0.relativePath, $0.destinationRelativePath) }) ==
                ["A/clip.mov": "A_clip.mov", "B/clip.mov": "B_clip.mov"]
        )
        #expect(Set(scan.skipped.map { $0.file.relativePath }) == ["A/clip.xml", "A/readme.txt"])
        #expect(
            Dictionary(uniqueKeysWithValues: scan.skipped.map { ($0.file.relativePath, $0.reason.logDescription) }) ==
                ["A/clip.xml": "ignored extension", "A/readme.txt": "not a video file"]
        )
    }

    @Test func scansSingleFileAndReportsItsSize() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("clip.mov")
        try Data("video bytes".utf8).write(to: source)

        let scan = try SourceScanner().scan(
            source,
            options: ScanOptions(ignoredExtensions: [], folderLayoutMode: .original)
        )

        #expect(!scan.isDirectory)
        #expect(scan.files.count == 1)
        #expect(scan.files[0].url == source)
        #expect(scan.files[0].relativePath == "clip.mov")
        #expect(scan.files[0].destinationRelativePath == "clip.mov")
        #expect(scan.files[0].size == 11)
        #expect(scan.skipped.isEmpty)
        #expect(scan.directories.isEmpty)
    }

    @Test func scannerThrowsSourceReadFailedForUnreadableSubfolder() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let locked = source.appendingPathComponent("locked", isDirectory: true)
        try createFile(Data("readable".utf8), at: source.appendingPathComponent("ok.mov"))
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: locked.path
            )
        }
        try createFile(Data("unreadable".utf8), at: locked.appendingPathComponent("inside.mov"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)

        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: locked.path)
            Issue.record("chmod 0o000 did not prevent reading the locked directory in this environment.")
            return
        } catch {
        }

        do {
            _ = try SourceScanner().scan(
                source,
                options: ScanOptions(ignoredExtensions: [], folderLayoutMode: .original)
            )
            Issue.record("Expected scanning to fail when it encounters the unreadable subfolder.")
        } catch let TransferError.sourceReadFailed(path, reason) {
            #expect(path.contains("locked"))
            #expect(!reason.isEmpty)
            #expect(
                TransferError.sourceReadFailed(path, reason).errorDescription ==
                    "Couldn't read “\(path)” in the source: \(reason)"
            )
        } catch {
            Issue.record("Expected sourceReadFailed, got \(error).")
        }
    }
}
