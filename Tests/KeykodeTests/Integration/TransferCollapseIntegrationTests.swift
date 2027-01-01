import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct TransferCollapseIntegrationTests {
    @Test func collapsedSonyCardCopiesOnlyVideosFlatIntoDestinationFolder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let sourceFiles = try createSonyLikeCard(at: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let destinationPathsBySource = [
            "PRIVATE/M4ROOT/CLIP/C0001.MP4": "CLIP_C0001.MP4",
            "PRIVATE/M4ROOT/CLIP/C0002.MP4": "C0002.MP4",
            "PRIVATE/M4ROOT/SUB/C0001S03.MP4": "C0001S03.MP4",
            "DCIM/100MSDCF/C0001.MP4": "100MSDCF_C0001.MP4"
        ]
        for (sourcePath, destinationPath) in destinationPathsBySource {
            let sourceData = try #require(sourceFiles[sourcePath])
            let copiedFile = destination.appendingPathComponent(destinationPath)
            #expect(try Data(contentsOf: copiedFile) == sourceData)
        }

        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        let expectedDestinationPaths = Set(destinationPathsBySource.values)
            .union([logs[0].lastPathComponent])
        #expect(Set(filesInDirectory(destination).map { relativePath(of: $0, in: destination) }) ==
                expectedDestinationPaths)
        #expect(directoriesInDirectory(destination).isEmpty)

        var expectedTotalBytes: Int64 = 0
        for sourcePath in destinationPathsBySource.keys {
            let sourceData = try #require(sourceFiles[sourcePath])
            expectedTotalBytes += Int64(sourceData.count)
        }
        let progress = try #require(viewModel.transferProgress[0])
        #expect(progress.state == .completed)
        #expect(progress.totalFiles == 4)
        #expect(progress.totalBytes == expectedTotalBytes)
        #expect(progress.transferBytes == expectedTotalBytes)
        #expect(progress.verificationBytes == expectedTotalBytes)

        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Layout:       Collapsed into destination folder"))
        #expect(log.contains("Files:        4 of 4 verified"))
        #expect(log.contains("Skipped:      2"))
        let skippedLines = Set(linesInLogSection("Skipped", log: log))
        #expect(skippedLines == [
            "PRIVATE/M4ROOT/CLIP/C0001M01.XML  (not a video file)",
            "PRIVATE/M4ROOT/THMBNL/C0001T01.JPG  (not a video file)"
        ])
        let verifiedLines = Set(linesInLogSection("Verified", log: log))
        let expectedVerifiedLines = try Set(destinationPathsBySource.map { sourcePath, destinationPath in
            let data = try Data(contentsOf: source.appendingPathComponent(sourcePath))
            let hash = String(format: "%016llx", XXHash64.hash(data))
            return "\(hash)  \(data.count)  \(sourcePath) -> \(destinationPath)"
        })
        #expect(verifiedLines.count == 4)
        #expect(verifiedLines == expectedVerifiedLines)
    }

    @Test func collapsedSonyCardCopiesOnlyVideosIntoSourceNamedFolder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let sourceFiles = try createSonyLikeCard(at: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .sourceFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let destinationPathsBySource = [
            "PRIVATE/M4ROOT/CLIP/C0001.MP4": "CARD/CLIP_C0001.MP4",
            "PRIVATE/M4ROOT/CLIP/C0002.MP4": "CARD/C0002.MP4",
            "PRIVATE/M4ROOT/SUB/C0001S03.MP4": "CARD/C0001S03.MP4",
            "DCIM/100MSDCF/C0001.MP4": "CARD/100MSDCF_C0001.MP4"
        ]
        for (sourcePath, destinationPath) in destinationPathsBySource {
            let sourceData = try #require(sourceFiles[sourcePath])
            let copiedFile = destination.appendingPathComponent(destinationPath)
            #expect(try Data(contentsOf: copiedFile) == sourceData)
        }

        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        let expectedDestinationPaths = Set(destinationPathsBySource.values)
            .union([logs[0].lastPathComponent])
        #expect(Set(filesInDirectory(destination).map { relativePath(of: $0, in: destination) }) ==
                expectedDestinationPaths)
        #expect(Set(directoriesInDirectory(destination).map { relativePath(of: $0, in: destination) }) ==
                ["CARD"])
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Layout:       Collapsed into source folder"))
        let verifiedLines = Set(linesInLogSection("Verified", log: log))
        let expectedVerifiedLines = try Set(destinationPathsBySource.map { sourcePath, destinationPath in
            let data = try Data(contentsOf: source.appendingPathComponent(sourcePath))
            let hash = String(format: "%016llx", XXHash64.hash(data))
            let pathWithinSealedFolder = String(destinationPath.dropFirst("CARD/".count))
            return "\(hash)  \(data.count)  \(sourcePath) -> \(pathWithinSealedFolder)"
        })
        #expect(verifiedLines == expectedVerifiedLines)
    }

    @Test func collapsedLayoutCopiesVideosFlatToMultipleDestinations() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destinations = [
            temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true),
            temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
        ]
        let sourceFiles = try createSonyLikeCard(at: source)
        for destination in destinations {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        }

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations(try destinations.map { try requireDriveInfo(at: $0) })

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        let destinationPathsBySource = [
            "PRIVATE/M4ROOT/CLIP/C0001.MP4": "CLIP_C0001.MP4",
            "PRIVATE/M4ROOT/CLIP/C0002.MP4": "C0002.MP4",
            "PRIVATE/M4ROOT/SUB/C0001S03.MP4": "C0001S03.MP4",
            "DCIM/100MSDCF/C0001.MP4": "100MSDCF_C0001.MP4"
        ]
        for (index, destination) in destinations.enumerated() {
            for (sourcePath, destinationPath) in destinationPathsBySource {
                let expectedData = try #require(sourceFiles[sourcePath])
                #expect(
                    try Data(contentsOf: destination.appendingPathComponent(destinationPath)) ==
                        expectedData
                )
            }
            #expect(directoriesInDirectory(destination).isEmpty)
            #expect(partialFiles(in: destination).isEmpty)
            let logs = checksumLogs(in: destination)
            #expect(logs.count == 1)
            #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
            #expect(Set(filesInDirectory(destination).map { relativePath(of: $0, in: destination) }) ==
                    Set(destinationPathsBySource.values).union([logs[0].lastPathComponent]))
            let progress = try #require(viewModel.transferProgress[index])
            #expect(progress.state == .completed)
            #expect(progress.totalFiles == 4)
        }
    }

    @Test func collapsedLayoutKeepsSingleFileAtDestinationRoot() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("clip.MP4")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data("single video".utf8)
        try contents.write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(try Data(contentsOf: destination.appendingPathComponent(source.lastPathComponent)) == contents)
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Layout:       Collapsed into destination folder"))
        #expect(log.contains("clip.MP4"))
        #expect(!log.contains("from clip.MP4"))
        #expect(filesInDirectory(destination).count == 2)
    }

    @Test func ignoredExtensionReasonWinsDuringCollapse() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("kept video".utf8), at: source.appendingPathComponent("CLIP/keep.mov"))
        try createFile(Data("ignored video".utf8), at: source.appendingPathComponent("CLIP/ignored.mp4"))
        try createFile(Data("metadata".utf8), at: source.appendingPathComponent("CLIP/metadata.xml"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: ["mp4"],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(try Data(contentsOf: destination.appendingPathComponent("keep.mov")) == Data("kept video".utf8))
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(Set(linesInLogSection("Skipped", log: log)) == [
            "CLIP/ignored.mp4  (ignored extension)",
            "CLIP/metadata.xml  (not a video file)"
        ])
        #expect(viewModel.transferProgress[0]?.totalFiles == 1)
    }

    @Test func collapseWithOnlyNonVideoFilesReportsAllSkippedAndWritesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("metadata".utf8), at: source.appendingPathComponent("INFO/readme.txt"))
        try createFile(Data("photo".utf8), at: source.appendingPathComponent("DCIM/photo.jpg"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == TransferError.allFilesSkipped(source.path, 2).errorDescription)
        #expect(filesInDirectory(destination).isEmpty)
        #expect(checksumLogs(in: destination).isEmpty)
    }

    @Test func collapsedNameConflictStopsBeforeWritingOrLogging() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("clip one".utf8), at: source.appendingPathComponent("CLIP/C1.MP4"))
        try createFile(Data("clip two".utf8), at: source.appendingPathComponent("PROXY/C1.MP4"))
        try createFile(Data("existing output name".utf8), at: source.appendingPathComponent("CLIP_C1.MP4"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage.hasPrefix("Can't collapse folder structure — these files would have the same name: "))
        #expect(viewModel.errorMessage.contains("CLIP/C1.MP4"))
        #expect(viewModel.errorMessage.contains("CLIP_C1.MP4"))
        #expect(filesInDirectory(destination).isEmpty)
        #expect(directoriesInDirectory(destination).isEmpty)
    }

    @Test func collapseOffKeepsSonyCardFolderStructure() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let sourceFiles = try createSonyLikeCard(at: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: false,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        for (path, data) in sourceFiles {
            #expect(
                try Data(
                    contentsOf: destination.appendingPathComponent("CARD", isDirectory: true)
                        .appendingPathComponent(path)
                ) == data
            )
        }
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        let expectedFiles = Set(sourceFiles.keys.map { "CARD/\($0)" }).union([logs[0].lastPathComponent])
        #expect(Set(filesInDirectory(destination).map { relativePath(of: $0, in: destination) }) == expectedFiles)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Layout:       Original folder structure"))
        #expect(log.contains("Skipped:      0"))
    }
}
