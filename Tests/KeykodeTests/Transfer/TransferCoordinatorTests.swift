import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct TransferCoordinatorTests {
    @Test func coordinatesCopyReportsAndUsesInjectedClockForTheLog() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let contents = Data("coordinated transfer".utf8)
        try createFile(contents, at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let scan = try SourceScanner().scan(
            sourceURL,
            options: ScanOptions(ignoredExtensions: [], collapseFolderStructure: false)
        )
        let source = try requireDriveInfo(at: sourceURL)
        let destination = try requireDriveInfo(at: destinationURL)
        let startedAt = Date(timeIntervalSince1970: 1_704_164_645)
        let finishedAt = startedAt.addingTimeInterval(10)
        var dates = [finishedAt]
        let coordinator = TransferCoordinator(now: { dates.removeFirst() })
        var progressEvents: [TransferProgress] = []

        let outcome = await coordinator.run(
            plan: TransferPlan(
                source: source,
                destinations: [destination],
                scan: scan,
                collapseFolderStructure: false,
                verificationMode: .source,
                createASCMHL: false,
                startedAt: startedAt
            )
        ) { index, progress in
            #expect(index == 0)
            progressEvents.append(progress)
        }

        #expect(dates.isEmpty)
        #expect(outcome.firstError == nil)
        #expect(outcome.destinations.count == 1)
        let result = try #require(outcome.destinations.first)
        #expect(result.drive.path == destination.path)
        #expect(result.error == nil)
        #expect(result.report.verified.count == 1)
        #expect(result.report.verified[0].hash == XXHash64.hash(contents))
        #expect(result.report.verified[0].size == Int64(contents.count))
        let finalProgress = try #require(result.progress)
        #expect(finalProgress.state == .completed)
        #expect(finalProgress.transferBytes == Int64(contents.count))
        #expect(finalProgress.verificationBytes == Int64(contents.count))
        #expect(progressEvents.contains { $0.state == .verifying })
        #expect(try Data(contentsOf: destinationURL.appendingPathComponent("source/clip.mov")) == contents)

        let logURL = try #require(checksumLogs(in: destinationURL).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("Started:      \(ChecksumLog.iso8601String(startedAt))"))
        #expect(log.contains("Finished:     \(ChecksumLog.iso8601String(finishedAt))"))
        #expect(log.contains("Result:       SUCCESS"))
    }

    @Test func returnsNoFilesErrorWithoutInventingDestinationProgress() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("empty-source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let source = try requireDriveInfo(at: sourceURL)
        let destination = try requireDriveInfo(at: destinationURL)
        let scan = try SourceScanner().scan(
            sourceURL,
            options: ScanOptions(ignoredExtensions: [], collapseFolderStructure: false)
        )
        let startedAt = Date(timeIntervalSince1970: 1_704_164_645)
        let outcome = await TransferCoordinator().run(
            plan: TransferPlan(
                source: source,
                destinations: [destination],
                scan: scan,
                collapseFolderStructure: false,
                verificationMode: .source,
                createASCMHL: false,
                startedAt: startedAt
            ),
            onProgress: { _, _ in Issue.record("An empty source should not publish transfer progress.") }
        )

        #expect(outcome.firstError?.localizedDescription == "No files found in source: \(source.path)")
        #expect(outcome.destinations.count == 1)
        #expect(outcome.destinations[0].progress == nil)
        #expect(outcome.destinations[0].report.verified.isEmpty)
        #expect(checksumLogs(in: destinationURL).isEmpty)
    }
}
