import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct TransferCancellationIntegrationTests {
    @Test func cancellingDuringSecondFileKeepsFirstFileAndSkipsMHLSealing() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Card", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let fileNames = ["01.bin", "02.bin", "03.bin"]
        let files = try fileNames.map { name -> FileInfo in
            let url = sourceURL.appendingPathComponent(name)
            let contents = Data(repeating: UInt8(name.utf8.first ?? 0), count: 4_097)
            try contents.write(to: url)
            return FileInfo(url: url, relativePath: name, size: Int64(contents.count))
        }
        let source = try requireDriveInfo(at: sourceURL)
        let destination = try requireDriveInfo(at: destinationURL)
        let cancellation = TransferCancellation()
        let engine = CopyEngine(
            chunkSize: 1_024,
            mode: .sourceAndDestination,
            afterCopyHook: { file, _ in
                if file.lastPathComponent == "02.bin" {
                    cancellation.cancel()
                }
            }
        )
        let startedAt = Date(timeIntervalSince1970: 1_704_164_645)
        let plan = TransferPlan(
            source: source,
            destinations: [destination],
            scan: SourceScan(files: files, skipped: [], directories: [], isDirectory: true),
            collapseFolderStructure: false,
            verificationMode: .sourceAndDestination,
            createASCMHL: true,
            startedAt: startedAt,
            cancellation: cancellation
        )

        let outcome = await TransferCoordinator(
            copyEngine: engine,
            now: { startedAt.addingTimeInterval(5) }
        ).run(plan: plan) { _, _ in }

        let destinationCard = destinationURL.appendingPathComponent("Card", isDirectory: true)
        #expect(outcome.firstError?.localizedDescription == "Transfer cancelled")
        #expect(outcome.destinations[0].progress?.state == .cancelled)
        #expect(outcome.destinations[0].report.verified.map(\.sourceRelativePath) == ["01.bin"])
        #expect(outcome.destinations[0].report.notTransferred.map(\.relativePath) == ["02.bin", "03.bin"])
        #expect(FileManager.default.fileExists(atPath: destinationCard.appendingPathComponent("01.bin").path))
        #expect(!FileManager.default.fileExists(atPath: destinationCard.appendingPathComponent("02.bin").path))
        #expect(!FileManager.default.fileExists(atPath: destinationCard.appendingPathComponent("03.bin").path))
        #expect(!FileManager.default.fileExists(atPath: destinationCard.appendingPathComponent("ascmhl").path))
        #expect(partialFiles(in: destinationURL).isEmpty)

        let logURL = try #require(checksumLogs(in: destinationURL).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("Error:        Cancelled by user"))
        #expect(log.contains("ASC MHL:       not created (transfer cancelled)"))
        let notTransferred = linesInLogSection("Not transferred", log: log)
        #expect(notTransferred == ["02.bin", "03.bin"])

        let excerpt = log.components(separatedBy: "\n").filter { line in
            line.hasPrefix("Result:       ") ||
                line.hasPrefix("ASC MHL:       ") ||
                line.hasPrefix("Error:        ") ||
                line == "== Verified ==" ||
                line == "== Not transferred ==" ||
                line.contains("01.bin") ||
                line == "02.bin" ||
                line == "03.bin"
        }.joined(separator: "\n")
        print("CANCELLED_TRANSFER_LOG_EXCERPT\n\(excerpt)")
    }
}
