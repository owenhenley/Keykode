import Foundation
import Testing
@testable import Keykode

@Suite
struct ModelTests {
    @Test func driveInfoInitializationAndIdentityEquality() {
        let url = URL(fileURLWithPath: "/test/path")
        let first = DriveInfo(name: "Test", path: "/test", size: 1024, url: url)
        let second = DriveInfo(name: "Test", path: "/test", size: 1024, url: url)

        #expect(first.name == "Test")
        #expect(first.path == "/test")
        #expect(first.size == 1024)
        #expect(first.isDirectory)
        #expect(first != second)
        #expect(first == first)
    }

    @Test func driveInfoFromDirectory() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let directory = temporaryDirectory.url.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let drive = try requireDriveInfo(at: directory)

        #expect(drive.isDirectory)
        #expect(drive.name == directory.lastPathComponent)
        #expect(drive.path == directory.path)
        #expect(drive.symbolName == "folder")
    }

    @Test func driveInfoFromFile() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let file = temporaryDirectory.url.appendingPathComponent("sample.bin")
        let data = Data("file contents".utf8)
        try data.write(to: file)
        let drive = try requireDriveInfo(at: file)

        #expect(!drive.isDirectory)
        #expect(drive.size == Int64(data.count))
        #expect(drive.name == file.lastPathComponent)
        #expect(drive.path == file.path)
        #expect(drive.symbolName == "film")
    }

    @Test func driveInfoUsesAnOutlineSymbolForVolumeRoots() throws {
        let root = try #require(DriveInfo.from(url: URL(fileURLWithPath: "/")))

        #expect(root.isVolume)
        #expect(root.symbolName == "externaldrive")
    }

    @Test func driveInfoFromNonexistentPathReturnsNil() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let missingURL = temporaryDirectory.url.appendingPathComponent("missing")

        #expect(DriveInfo.from(url: missingURL) == nil)
    }

    @Test func driveInfoUsesSensibleDefaultsWhenMetadataIsUnavailable() {
        let url = URL(fileURLWithPath: "/Volumes/Unknown")
        let resourceValues = URLResourceValues()

        let drive = DriveInfo.from(url: url, resourceValues: resourceValues, isDirectory: nil)

        #expect(drive.name == "Unknown")
        #expect(drive.path == url.path)
        #expect(drive.size == 0)
        #expect(!drive.isDirectory)
        #expect(!drive.isVolume)
    }

    @Test func driveInfoCanDescribeTheSystemDeviceDirectory() throws {
        let deviceDirectory = URL(fileURLWithPath: "/dev", isDirectory: true)

        let drive = try #require(DriveInfo.from(url: deviceDirectory))

        #expect(drive.isDirectory)
        #expect(drive.path == deviceDirectory.path)
    }

    @Test func fileInfoInitialization() {
        let url = URL(fileURLWithPath: "/test/video.mp4")
        let info = FileInfo(url: url, relativePath: "video.mp4", size: 1024)

        #expect(info.url == url)
        #expect(info.relativePath == "video.mp4")
        #expect(info.destinationRelativePath == "video.mp4")
        #expect(info.size == 1024)
    }

    @Test func transferProgressMathAndZeroTotal() {
        var progress = makeTransferProgress(
            totalFiles: 10,
            transferBytes: 500,
            totalBytes: 1000,
            verificationBytes: 250,
            state: .verifying
        )
        #expect(progress.transferProgress == 0.5)
        #expect(progress.verificationProgress == 0.25)

        progress.transferBytes = 1000
        progress.verificationBytes = 1000
        #expect(progress.transferProgress == 1)
        #expect(progress.verificationProgress == 1)

        let empty = makeTransferProgress(totalFiles: 0, totalBytes: 0)
        #expect(empty.transferProgress == 0)
        #expect(empty.verificationProgress == 0)
    }

    @Test func transferErrorDescriptions() {
        #expect(TransferError.cancelled.errorDescription == "Transfer cancelled")
        #expect(
            TransferError.noFilesFound("/source").errorDescription ==
                "No files found in source: /source"
        )
        #expect(
            TransferError.allFilesSkipped("/source", 2).errorDescription ==
                "All 2 files in source were skipped by your settings: /source"
        )
        #expect(
            TransferError.collapseNameConflict(["A/file.mp4", "B/file.mp4"]).errorDescription ==
                "Can't collapse folder structure — these files would have the same name: A/file.mp4, B/file.mp4"
        )
        #expect(
            TransferError.sourceNotAccessible("/source").errorDescription ==
                "Source is not accessible: /source"
        )
        #expect(
            TransferError.sourceReadFailed("/source/locked", "Operation not permitted").errorDescription ==
                "Couldn't read “/source/locked” in the source: Operation not permitted"
        )
        #expect(
            TransferError.destinationNotWritable("/destination").errorDescription ==
                "Destination is not writable: /destination"
        )
        #expect(
            TransferError.logWriteFailed("/destination/report.log").errorDescription ==
                "Could not write checksum log: /destination/report.log"
        )
        #expect(
            TransferError.sourceRereadMismatch(
                path: "/source/file",
                first: 0x0123456789abcdef,
                second: 0xfedcba9876543210
            ).errorDescription ==
                "Source verification failed for /source/file: the source read differently on the second pass (0123456789abcdef vs fedcba9876543210). The card or reader may be faulty."
        )
        #expect(
            TransferError.destinationSizeMismatch(
                path: "/destination/file",
                expected: 12,
                actual: 11
            ).errorDescription == "Size check failed for /destination/file: expected 12 bytes, found 11."
        )
        #expect(
            TransferError.destinationChecksumMismatch(
                path: "/destination/file",
                expected: 0x0123456789abcdef,
                actual: 0xfedcba9876543210
            ).errorDescription ==
                "Checksum mismatch at /destination/file: source 0123456789abcdef, destination fedcba9876543210."
        )
        #expect(
            TransferError.ascMHLHistoryMissingFile(path: "clip.mov").errorDescription ==
                "ASC MHL history is missing a previously sealed file: clip.mov"
        )
        #expect(
            TransferError.ascMHLHistoryReadFailed(path: "/history", reason: "malformed XML").errorDescription ==
                "Could not read ASC MHL history at /history: malformed XML"
        )
        #expect(
            TransferError.ascMHLHistoryIntegrityMismatch(
                path: "0001_clip.mhl",
                expected: "expected",
                actual: "actual"
            ).errorDescription ==
                "ASC MHL history checksum mismatch at 0001_clip.mhl: recorded expected, found actual"
        )
        #expect(
            TransferError.ascMHLHistoryConflict(path: "/destination/ascmhl").errorDescription ==
                "ASC MHL histories conflict at /destination/ascmhl"
        )
        #expect(
            TransferError.ascMHLWriteFailed(path: "/destination/ascmhl", reason: "disk full").errorDescription ==
                "Could not write ASC MHL at /destination/ascmhl: disk full"
        )
        #expect(
            TransferError.ioError(
                path: "/destination/file",
                operation: "write",
                reason: "Permission denied"
            ).errorDescription == "write failed for /destination/file: Permission denied"
        )
    }
}
