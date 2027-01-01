import Darwin
import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct TransferLoggingIntegrationTests {
    @Test func successLogContainsPerFileHashesAndTransferMetadata() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contentsByPath = [
            "first.txt": Data("first media contents".utf8),
            "nested/second.bin": Data((0..<37).map { UInt8(($0 * 11) % 251) })
        ]
        for (path, contents) in contentsByPath {
            try createFile(contents, at: source.appendingPathComponent(path))
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        #expect(filesInDirectory(destination).count == contentsByPath.count + 1)
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        let expectedBytes = contentsByPath.values.reduce(Int64(0)) { $0 + Int64($1.count) }
        #expect(log.contains("Result:       SUCCESS"))
        #expect(log.contains("Algorithm:    XXH64"))
        #expect(log.contains("Verification: Source (source read twice with XXH64; destination size checked)"))
        #expect(!log.contains("ASC MHL"))
        #expect(log.contains("Layout:       Original folder structure"))
        #expect(log.contains("Source:       \(source.path)"))
        #expect(log.contains("Destination:  \(destination.path)"))
        #expect(log.contains("Files:        2 of 2 verified"))
        #expect(log.contains("Bytes:        \(expectedBytes) of \(expectedBytes)"))
        #expect(!log.components(separatedBy: "\n").contains { $0.hasPrefix("Error:        ") })

        let started = try #require(log.components(separatedBy: "\n").first { $0.hasPrefix("Started:      ") })
        let finished = try #require(log.components(separatedBy: "\n").first { $0.hasPrefix("Finished:     ") })
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.timeZone = .current
        #expect(isoFormatter.date(from: String(started.dropFirst("Started:      ".count))) != nil)
        #expect(isoFormatter.date(from: String(finished.dropFirst("Finished:     ".count))) != nil)

        let verifiedLines = linesInLogSection("Verified", log: log)
        let expectedVerifiedLines = try Set(contentsByPath.map { entry in
            let (relativePath, contents) = entry
            let sourceFile = source.appendingPathComponent(relativePath)
            let actualContents = try Data(contentsOf: sourceFile)
            let hash = String(format: "%016llx", XXHash64.hash(actualContents))
            return "\(hash)  \(contents.count)  \(relativePath) -> \(relativePath)"
        })
        #expect(verifiedLines.count == contentsByPath.count)
        #expect(Set(verifiedLines) == expectedVerifiedLines)
        #expect(checksumLogs(in: source).isEmpty)
    }

    @Test func destinationFailureWritesFailureAndCancellationLogs() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let firstDestination = temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true)
        let secondDestination = temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
        let sourceFiles = [
            "first.bin": Data("first".utf8),
            "blocked.bin": Data("blocked".utf8),
            "last.bin": Data("last".utf8)
        ]
        for (path, data) in sourceFiles {
            try createFile(data, at: source.appendingPathComponent(path))
        }
        try FileManager.default.createDirectory(at: firstDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: secondDestination.appendingPathComponent("source", isDirectory: true)
                .appendingPathComponent("blocked.bin", isDirectory: true),
            withIntermediateDirectories: true
        )

        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([
            try requireDriveInfo(at: firstDestination),
            try requireDriveInfo(at: secondDestination)
        ])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        let secondLogs = checksumLogs(in: secondDestination)
        #expect(secondLogs.count == 1)
        #expect(partialFiles(in: secondDestination).isEmpty)
        #expect(secondLogs[0].lastPathComponent.hasSuffix("_failure.log"))
        let secondLog = try String(contentsOf: secondLogs[0], encoding: .utf8)
        #expect(secondLog.contains("Result:       FAILURE"))
        let secondError = try #require(secondLog.components(separatedBy: "\n").first { $0.hasPrefix("Error:        ") })
        let blockedDestination = secondDestination.appendingPathComponent("source/blocked.bin")
        #expect(secondError.contains("rename failed for \(blockedDestination.path)"))
        let secondVerified = linesInLogSection("Verified", log: secondLog)
        let secondFailed = linesInLogSection("Failed", log: secondLog)
        let secondNotTransferred = linesInLogSection("Not transferred", log: secondLog)
        #expect(secondFailed.count == 1)
        #expect(secondFailed[0].contains("blocked.bin  rename failed for"))
        #expect(secondFailed[0].contains(blockedDestination.path))
        #expect(logEntryCount(secondVerified) + logEntryCount(secondFailed) +
                logEntryCount(secondNotTransferred) == sourceFiles.count)

        let firstLogs = checksumLogs(in: firstDestination)
        #expect(firstLogs.count == 1)
        #expect(partialFiles(in: firstDestination).isEmpty)
        let firstLog = try String(contentsOf: firstLogs[0], encoding: .utf8)
        let firstResult = firstLog.components(separatedBy: "\n").first { $0.hasPrefix("Result:       ") }
        let firstVerified = linesInLogSection("Verified", log: firstLog)
        let firstFailed = linesInLogSection("Failed", log: firstLog)
        let firstNotTransferred = linesInLogSection("Not transferred", log: firstLog)
        #expect(firstResult == "Result:       FAILURE")
        #expect(firstLogs[0].lastPathComponent.hasSuffix("_failure.log"))
        #expect(firstLog.contains("Error:        cancelled: another destination failed"))
        #expect(firstFailed.count == 1)
        #expect(firstFailed[0].contains("blocked.bin  cancelled: another destination failed"))
        #expect(logEntryCount(firstVerified) + logEntryCount(firstFailed) +
                logEntryCount(firstNotTransferred) == sourceFiles.count)
    }

    @Test func logWriteFailureAfterSuccessfulTransferIsShownToTheUser() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data("transfer completed but its log must be written".utf8)
        try contents.write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        var attemptedLogURL: URL?
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            logWriter: { _, url in
                attemptedLogURL = url
                throw TestLogWriteFailure.expected
            }
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        let logURL = try #require(attemptedLogURL)
        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == TransferError.logWriteFailed(logURL.path).errorDescription)
        #expect(try Data(contentsOf: destination.appendingPathComponent(source.lastPathComponent)) == contents)
        #expect(checksumLogs(in: destination).isEmpty)
        #expect(context.logHistoryStore.recordedLogs.count == 1)
    }

    @Test func disablingLogWritesNoLogFileToDestination() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data("logged media".utf8)
        try createFile(contents, at: source.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        var logWriteAttempts = 0
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            logWriter: { _, _ in logWriteAttempts += 1 }
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.settings.writeTransferLogToDestination = false
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        #expect(try Data(contentsOf: destination.appendingPathComponent("source/clip.mov")) == contents)
        #expect(checksumLogs(in: destination).isEmpty)
        #expect(logWriteAttempts == 0)
        #expect(context.logHistoryStore.recordedLogs.count == 1)
        #expect(context.logHistoryStore.recordedLogs.first?.contents.contains("Result:       SUCCESS") == true)
    }

    @Test func logWriteFailureDoesNotReplaceAnEarlierTransferError() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("blocked.bin")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data("cannot be written over a directory".utf8)
        try contents.write(to: source)
        try FileManager.default.createDirectory(
            at: destination.appendingPathComponent(source.lastPathComponent, isDirectory: true),
            withIntermediateDirectories: true
        )

        let destinationFile = destination.appendingPathComponent(source.lastPathComponent)
        let expectedTransferError =
            "rename failed for \(destinationFile.path): \(String(cString: Darwin.strerror(EISDIR)))"

        var logWriteAttempts = 0
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            logWriter: { _, _ in
                logWriteAttempts += 1
                throw TestLogWriteFailure.expected
            }
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == expectedTransferError)
        #expect(logWriteAttempts == 1)
        #expect(checksumLogs(in: destination).isEmpty)
    }
}
