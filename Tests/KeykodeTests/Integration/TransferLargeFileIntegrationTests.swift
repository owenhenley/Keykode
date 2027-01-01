import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct TransferLargeFileIntegrationTests {
    @Test func transfersOneGigabyteFileWithVerification() async throws {
        try await assertLargeFileTransfer(byteCount: 1_024 * 1_024 * 1_024 + 123)
    }

    @Test(
        .enabled(
            if: runHugeFileTests,
            "Set KEYKODE_RUN_HUGE_FILE_TESTS=1 to run the >4 GiB transfer test."
        )
    )
    func transfersFileLargerThanFourGigabytesWithVerification() async throws {
        try await assertLargeFileTransfer(byteCount: (1 << 32) + 123)
    }

    private func assertLargeFileTransfer(byteCount: Int) async throws {
        let temporaryDirectory = try TemporaryDirectory()
        // Removes the source and destination even if an assertion fails.
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let chunk = deterministicData(count: 8 * 1_024 * 1_024)
        let sourceFile = source.appendingPathComponent("large.mov")
        let expectedHash = try writeRepeated(chunk: chunk, totalBytes: byteCount, to: sourceFile)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            verificationMode: .sourceAndDestination
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: source)
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        let copiedFile = destination.appendingPathComponent(source.lastPathComponent)
            .appendingPathComponent("large.mov")
        let attributes = try FileManager.default.attributesOfItem(atPath: copiedFile.path)
        #expect((attributes[.size] as? NSNumber)?.int64Value == Int64(byteCount))
        #expect(try hashFile(at: copiedFile) == expectedHash)
        #expect(partialFiles(in: destination).isEmpty)

        let progress = try #require(viewModel.transferProgress[0])
        #expect(progress.state == .completed)
        #expect(progress.totalFiles == 1)
        #expect(progress.totalBytes == Int64(byteCount))
        #expect(progress.transferBytes == Int64(byteCount))
        #expect(progress.verificationBytes == Int64(byteCount))

        let logs = checksumLogs(in: destination)
        #expect(logs.count == 1)
        #expect(logs[0].lastPathComponent.hasSuffix("_success.log"))
        let log = try String(contentsOf: logs[0], encoding: .utf8)
        #expect(
            linesInLogSection("Verified", log: log) == [
                "\(ChecksumLog.hashString(expectedHash))  \(byteCount)  large.mov"
            ]
        )
    }

    private func writeRepeated(chunk: Data, totalBytes: Int, to url: URL) throws -> UInt64 {
        precondition(!chunk.isEmpty && totalBytes > 0)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let stream = try XXHash64Stream(path: url.path)
        let fullChunkCount = totalBytes / chunk.count
        let remainder = totalBytes % chunk.count
        for _ in 0..<fullChunkCount {
            try handle.write(contentsOf: chunk)
            chunk.withUnsafeBytes { stream.update($0) }
        }
        if remainder > 0 {
            let tail = Data(chunk.prefix(remainder))
            try handle.write(contentsOf: tail)
            tail.withUnsafeBytes { stream.update($0) }
        }
        return stream.digest()
    }

    private func hashFile(at url: URL) throws -> UInt64 {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let stream = try XXHash64Stream(path: url.path)
        while true {
            let data = try handle.read(upToCount: 8 * 1_024 * 1_024) ?? Data()
            if data.isEmpty { break }
            data.withUnsafeBytes { stream.update($0) }
        }
        return stream.digest()
    }
}
