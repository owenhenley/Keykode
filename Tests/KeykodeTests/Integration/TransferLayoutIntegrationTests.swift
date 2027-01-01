import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct TransferLayoutIntegrationTests {
    @Test func directoryTransferCopiesNestedFilesToMultipleDestinationsAndVerifiesThem() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let firstDestination = temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true)
        let secondDestination = temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: firstDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondDestination, withIntermediateDirectories: true)

        let expectedFiles: [String: Data] = [
            "alpha.txt": Data("alpha".utf8),
            "nested/beta.bin": Data((0..<4_097).map { UInt8($0 % 251) }),
            "nested/deep/large.dat": deterministicData(count: 5 * 1_024 * 1_024 + 123),
            "nested/deep/empty.dat": Data(),
            "notes/readme.md": Data((0..<73).map { UInt8(($0 * 19) % 251) })
        ]
        for (relativePath, data) in expectedFiles {
            try createFile(data, at: source.appendingPathComponent(relativePath))
        }

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([
            try requireDriveInfo(at: firstDestination),
            try requireDriveInfo(at: secondDestination)
        ])

        await viewModel.runTransfer()

        let expectedTotalBytes = expectedFiles.values.reduce(Int64(0)) { $0 + Int64($1.count) }
        for (index, destination) in [firstDestination, secondDestination].enumerated() {
            for (relativePath, expectedData) in expectedFiles {
                let copiedFile = destination.appendingPathComponent(source.lastPathComponent)
                    .appendingPathComponent(relativePath)
                #expect(FileManager.default.fileExists(atPath: copiedFile.path))
                #expect(try Data(contentsOf: copiedFile) == expectedData)
            }

            let logs = checksumLogs(in: destination)
            #expect(logs.count == 1)
            #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
            #expect(filesInDirectory(destination).count == expectedFiles.count + 1)
            #expect(partialFiles(in: destination).isEmpty)
            let log = try String(contentsOf: logs[0], encoding: .utf8)
            #expect(log.contains("Verification: Source (source read twice with XXH64; destination size checked)"))
            #expect(!log.contains("ASC MHL"))
            #expect(log.contains("Layout:       Original folder structure"))
            let progress = try #require(viewModel.transferProgress[index])
            #expect(progress.state == .completed)
            #expect(progress.totalFiles == expectedFiles.count)
            #expect(progress.transferBytes == expectedTotalBytes)
            #expect(progress.verificationBytes == expectedTotalBytes)
            #expect(progress.totalBytes == expectedTotalBytes)
        }
        #expect(checksumLogs(in: source).isEmpty)
        #expect(!viewModel.isTransferring)
        #expect(!viewModel.showError)
    }

    @Test func multipleSourcesCopyToEveryDestination() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sources = [
            temporaryDirectory.url.appendingPathComponent("CARD_A", isDirectory: true),
            temporaryDirectory.url.appendingPathComponent("CARD_B", isDirectory: true)
        ]
        let destinations = [
            temporaryDirectory.url.appendingPathComponent("DEST_1", isDirectory: true),
            temporaryDirectory.url.appendingPathComponent("DEST_2", isDirectory: true)
        ]
        let sourceFiles: [String: Data] = [
            "a.mov": Data("card a video".utf8),
            "b.mov": Data("card b video".utf8)
        ]
        try createFile(sourceFiles["a.mov"]!, at: sources[0].appendingPathComponent("a.mov"))
        try createFile(sourceFiles["b.mov"]!, at: sources[1].appendingPathComponent("b.mov"))
        for destination in destinations {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        }

        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.addSources(try sources.map { try requireDriveInfo(at: $0) })
        viewModel.addDestinations(try destinations.map { try requireDriveInfo(at: $0) })

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        for destination in destinations {
            #expect(
                try Data(contentsOf: destination.appendingPathComponent("CARD_A/a.mov")) ==
                    sourceFiles["a.mov"]!
            )
            #expect(
                try Data(contentsOf: destination.appendingPathComponent("CARD_B/b.mov")) ==
                    sourceFiles["b.mov"]!
            )
            #expect(checksumLogs(in: destination).count == 2)
            #expect(partialFiles(in: destination).isEmpty)
        }
        #expect(viewModel.transferProgress.count == 4)
        #expect((0..<4).allSatisfy { viewModel.transferProgress[$0]?.state == .completed })
    }

    @Test func singleFileTransferCopiesToDestinationRoot() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data((0..<1_237).map { UInt8(($0 * 31) % 251) })
        let expectedDate = Date(timeIntervalSince1970: 1_700_000_000.25)
        try contents.write(to: source)
        try FileManager.default.setAttributes([.modificationDate: expectedDate], ofItemAtPath: source.path)
        let sourceCreationDate =
            try FileManager.default.attributesOfItem(atPath: source.path)[.creationDate] as? Date
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let copiedFile = destination.appendingPathComponent(source.lastPathComponent)
        #expect(try Data(contentsOf: copiedFile) == contents)
        let copiedDate = try #require(
            FileManager.default.attributesOfItem(atPath: copiedFile.path)[.modificationDate] as? Date
        )
        #expect(abs(copiedDate.timeIntervalSince(expectedDate)) <= 1)
        if let sourceCreationDate,
           let copiedCreationDate = try FileManager.default.attributesOfItem(atPath: copiedFile.path)[.creationDate] as? Date {
            #expect(abs(copiedCreationDate.timeIntervalSince(sourceCreationDate)) <= 1)
        }
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        #expect(filesInDirectory(destination).count == 2)
        #expect(viewModel.transferProgress[0]?.state == .completed)
        #expect(!viewModel.showError)
    }

    @Test func directorySourcesAreRootedAndDoNotMixAtOneDestination() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let firstSource = temporaryDirectory.url.appendingPathComponent("CARD_A", isDirectory: true)
        let secondSource = temporaryDirectory.url.appendingPathComponent("CARD_B", isDirectory: true)
        try createFile(Data("first card".utf8), at: firstSource.appendingPathComponent("clip.mov"))
        try createFile(Data("second card".utf8), at: secondSource.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        for source in [firstSource, secondSource] {
            let context = TransferViewModelTestContext(ignoredExtensions: [])
            let viewModel = context.viewModel
            viewModel.sourceDrive = try requireDriveInfo(at: source)
            viewModel.addDestinations([try requireDriveInfo(at: destination)])

            await viewModel.runTransfer()

            #expect(!viewModel.showError)
            context.cleanUp()
        }

        #expect(
            try Data(contentsOf: destination.appendingPathComponent("CARD_A/clip.mov")) ==
                Data("first card".utf8)
        )
        #expect(
            try Data(contentsOf: destination.appendingPathComponent("CARD_B/clip.mov")) ==
                Data("second card".utf8)
        )
        #expect(!FileManager.default.fileExists(atPath: destination.appendingPathComponent("clip.mov").path))
        #expect(checksumLogs(in: destination).count == 2)
    }

    @Test func directoryTransferPreservesSourceModificationDates() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let sourceFile = source.appendingPathComponent("nested/clip.mov")
        let expectedDate = Date(timeIntervalSince1970: 1_700_000_000.25)
        try createFile(Data("dated clip".utf8), at: sourceFile)
        try FileManager.default.setAttributes([.modificationDate: expectedDate], ofItemAtPath: sourceFile.path)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let copiedFile = destination.appendingPathComponent("CARD/nested/clip.mov")
        let copiedDate = try #require(
            FileManager.default.attributesOfItem(atPath: copiedFile.path)[.modificationDate] as? Date
        )
        #expect(abs(copiedDate.timeIntervalSince(expectedDate)) <= 1)
    }

    @Test func directoryTransferSkipsHiddenFilesAndDirectories() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("visible".utf8), at: source.appendingPathComponent("visible.txt"))
        try createFile(Data("hidden".utf8), at: source.appendingPathComponent(".hidden.txt"))
        try createFile(Data("hidden nested".utf8), at: source.appendingPathComponent(".hidden-dir/secret.txt"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let copiedRoot = destination.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        #expect(try Data(contentsOf: copiedRoot.appendingPathComponent("visible.txt")) == Data("visible".utf8))
        #expect(!FileManager.default.fileExists(atPath: copiedRoot.appendingPathComponent(".hidden.txt").path))
        #expect(!FileManager.default.fileExists(atPath: copiedRoot.appendingPathComponent(".hidden-dir").path))
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        #expect(filesInDirectory(destination).count == 2)
        #expect(viewModel.transferProgress[0]?.totalFiles == 1)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Skipped:      0"))
        #expect(linesInLogSection("Skipped", log: log) == ["(none)"])
        #expect(!viewModel.showError)
    }
}
