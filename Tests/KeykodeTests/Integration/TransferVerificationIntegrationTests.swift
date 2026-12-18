import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct TransferVerificationIntegrationTests {
    @Test func fullTransferUsesEachVerificationMode() async throws {
        let sourceFiles: [String: Data] = [
            "first.mov": Data("first clip".utf8),
            "nested/second.bin": deterministicData(count: 4_097)
        ]
        let totalBytes = sourceFiles.values.reduce(Int64(0)) { $0 + Int64($1.count) }

        for mode in VerificationMode.allCases {
            let temporaryDirectory = try TemporaryDirectory()
            defer { temporaryDirectory.remove() }
            let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
            let destinations = [
                temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true),
                temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
            ]
            for (path, data) in sourceFiles {
                try createFile(data, at: source.appendingPathComponent(path))
            }
            for destination in destinations {
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            }

            let context = TransferViewModelTestContext(
                ignoredExtensions: [],
                verificationMode: mode
            )
            defer { context.cleanUp() }
            let viewModel = context.viewModel
            viewModel.sourceDrive = try requireDriveInfo(at: source)
            viewModel.addDestinations(try destinations.map { try requireDriveInfo(at: $0) })

            await viewModel.runTransfer()

            let expectedVerification: String
            switch mode {
            case .transfer:
                expectedVerification = "Verification: Transfer (XXH64 computed while copying; destination size checked)"
            case .source:
                expectedVerification = "Verification: Source (source read twice with XXH64; destination size checked)"
            case .sourceAndDestination:
                expectedVerification = "Verification: Source & Destination (source read twice and every destination read back with XXH64)"
            }
            #expect(!viewModel.showError)
            for (index, destination) in destinations.enumerated() {
                for (path, expectedData) in sourceFiles {
                    let copiedFile = destination.appendingPathComponent("source", isDirectory: true)
                        .appendingPathComponent(path)
                    #expect(try Data(contentsOf: copiedFile) == expectedData)
                }
                #expect(partialFiles(in: destination).isEmpty)
                let progress = try #require(viewModel.transferProgress[index])
                #expect(progress.state == .completed)
                #expect(progress.transferBytes == totalBytes)
                #expect(progress.verificationBytes == totalBytes)
                #expect(progress.totalBytes == totalBytes)

                let logs = checksumLogs(in: destination)
                #expect(logs.count == 1)
                #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
                let log = try String(contentsOf: logs[0], encoding: .utf8)
                #expect(log.contains(expectedVerification))
                #expect(log.contains("ASC MHL:       off"))
            }
        }
    }

    @Test func destinationChecksumFailureIsAttributedToTheCorrectDestination() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destinations = [
            temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true),
            temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
        ]
        let original = Data("original video bytes".utf8)
        let corrupted = Data("modified video bytes".utf8)
        try createFile(original, at: source.appendingPathComponent("clip.mov"))
        for destination in destinations {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        }
        var engine = CopyEngine(chunkSize: 1_024)
        engine.afterCopyHook = { _, temporaryDestinations in
            try corrupted.write(to: temporaryDestinations[0], options: .atomic)
        }

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            verificationMode: .sourceAndDestination,
            copyEngine: engine
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations(try destinations.map { try requireDriveInfo(at: $0) })

        await viewModel.runTransfer()

        let expectedError = try #require(TransferError.destinationChecksumMismatch(
            path: destinations[0].appendingPathComponent("source/clip.mov").path,
            expected: XXHash64.hash(original),
            actual: XXHash64.hash(corrupted)
        ).errorDescription)
        #expect(viewModel.showError)
        #expect(viewModel.errorMessage == expectedError)

        let firstLogs = checksumLogs(in: destinations[0])
        let secondLogs = checksumLogs(in: destinations[1])
        #expect(firstLogs.count == 1)
        #expect(secondLogs.count == 1)
        #expect(firstLogs[0].lastPathComponent.hasSuffix("_failure.log"))
        #expect(secondLogs[0].lastPathComponent.hasSuffix("_failure.log"))
        let firstLog = try String(contentsOf: firstLogs[0], encoding: .utf8)
        let secondLog = try String(contentsOf: secondLogs[0], encoding: .utf8)
        #expect(linesInLogSection("Failed", log: firstLog) == ["clip.mov  \(expectedError)"])
        #expect(linesInLogSection("Failed", log: secondLog) == ["clip.mov  cancelled: another destination failed"])
        for destination in destinations {
            #expect(
                !FileManager.default.fileExists(
                    atPath: destination.appendingPathComponent("source/clip.mov").path
                )
            )
            #expect(partialFiles(in: destination).isEmpty)
            #expect(filesInDirectory(destination).count == 1)
        }
    }
}
