import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct TransferSourceHandlingIntegrationTests {
    @Test func emptyDirectoryReportsNoFilesAndWritesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("empty-source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == TransferError.noFilesFound(source.path).errorDescription)
        #expect(filesInDirectory(destination).isEmpty)
        #expect(!viewModel.isTransferring)
    }

    @Test func nonexistentSourceReportsInaccessibleAndWritesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let missingSource = temporaryDirectory.url.appendingPathComponent("missing", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = makeDriveInfo(at: missingSource)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == "Source is not accessible: \(missingSource.path)")
        #expect(filesInDirectory(destination).isEmpty)
        #expect(!viewModel.isTransferring)
    }

    @Test func unreadableSubfolderStopsTransferBeforeWritingAnything() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let locked = source.appendingPathComponent("locked", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("readable".utf8), at: source.appendingPathComponent("ok.mov"))
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: locked.path
            )
        }
        try createFile(Data("unreadable".utf8), at: locked.appendingPathComponent("inside.mov"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)

        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: locked.path)
            Issue.record("chmod 0o000 did not prevent reading the locked directory in this environment.")
            return
        } catch {
        }

        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage.hasPrefix("Couldn't read “"))
        #expect(viewModel.errorMessage.contains("locked"))
        #expect(filesInDirectory(destination).isEmpty)
        #expect(directoriesInDirectory(destination).isEmpty)
        #expect(!viewModel.isTransferring)
    }

    @Test func readOnlyDestinationReportsNotWritableAndCopiesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source.txt")
        let destination = temporaryDirectory.url.appendingPathComponent("read-only-destination", isDirectory: true)
        try Data("source data".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: destination.path
            )
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555],
            ofItemAtPath: destination.path
        )

        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([makeDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == "Destination is not writable: \(destination.path)")
        #expect(filesInDirectory(destination).isEmpty)
        #expect(!viewModel.isTransferring)
    }

    @Test func ignoredExtensionsAreSkippedAndListedInTheLog() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let copiedFiles = [
            "a.mov": Data("mov data".utf8),
            "nested/e.mp4": Data("mp4 data".utf8)
        ]
        let ignoredFiles = [
            "b.xml": Data("xml data".utf8),
            "C.LRF": Data("lrf data".utf8),
            "nested/d.xml": Data("nested xml".utf8)
        ]
        for (path, data) in copiedFiles.merging(ignoredFiles, uniquingKeysWith: { first, _ in first }) {
            try createFile(data, at: source.appendingPathComponent(path))
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(ignoredExtensions: ["xml", "lrf"])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let copiedRoot = destination.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        for (path, data) in copiedFiles {
            #expect(try Data(contentsOf: copiedRoot.appendingPathComponent(path)) == data)
        }
        for path in ignoredFiles.keys {
            #expect(!FileManager.default.fileExists(atPath: copiedRoot.appendingPathComponent(path).path))
        }
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        #expect(filesInDirectory(destination).count == copiedFiles.count + 1)
        #expect(viewModel.transferProgress[0]?.totalFiles == 2)
        let copiedBytes = copiedFiles.values.reduce(Int64(0)) { $0 + Int64($1.count) }
        #expect(viewModel.transferProgress[0]?.totalBytes == copiedBytes)

        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Skipped:      3"))
        let expectedSkippedLines = Set(ignoredFiles.keys.map { "\($0)  (ignored extension)" })
        #expect(Set(linesInLogSection("Skipped", log: log)) == expectedSkippedLines)
        #expect(checksumLogs(in: source).isEmpty)
    }

    @Test func disabledIgnoredExtensionsCopiesFilesThatWouldOtherwiseBeSkipped() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let files = [
            "a.mov": Data("mov data".utf8),
            "b.xml": Data("xml data".utf8),
            "nested/c.lrf": Data("lrf data".utf8)
        ]
        for (path, data) in files {
            try createFile(data, at: source.appendingPathComponent(path))
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: ["xml", "lrf"]
        )
        defer { context.cleanUp() }
        context.viewModel.settings.ignoredExtensionsEnabled = false
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        let copiedRoot = destination.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        for (path, data) in files {
            #expect(try Data(contentsOf: copiedRoot.appendingPathComponent(path)) == data)
        }
        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(log.contains("Files:        3 of 3 verified"))
        #expect(!log.contains("(ignored extension)"))
    }

    @Test func ignoredSingleFileReportsAllFilesIgnoredAndWritesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("movie.xml")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try Data("xml data".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(ignoredExtensions: ["xml"])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == TransferError.allFilesSkipped(source.path, 1).errorDescription)
        #expect(filesInDirectory(destination).isEmpty)
        #expect(checksumLogs(in: destination).isEmpty)
        #expect(!viewModel.isTransferring)
    }

    @Test func allIgnoredDirectoryReportsCountAndWritesNothing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("xml".utf8), at: source.appendingPathComponent("one.xml"))
        try createFile(Data("lrf".utf8), at: source.appendingPathComponent("two.LRF"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(ignoredExtensions: ["xml", "lrf"])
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
}
