import Foundation
import Testing
@testable import Keykode

@Suite
struct ASCMHLHistoryVerifierTests {
    @Test func reportsWhenPreviouslySealedFileIsMissing() {
        let history = ASCMHLHistorySnapshot(
            generations: [],
            latestXXH64ByPath: [:],
            allFilePaths: ["previous.mov"],
            pathsWithOtherHashesOnly: []
        )

        do {
            _ = try ASCMHLHistoryVerifier.verify(files: [], history: history)
            Issue.record("Expected a previously sealed file to be required.")
        } catch let TransferError.ascMHLHistoryMissingFile(path) {
            #expect(path == "previous.mov")
        } catch {
            Issue.record("Expected ascMHLHistoryMissingFile, got \(error).")
        }
    }

    @Test func reportsManifestIntegrityMismatchAfterFileHashesMatch() throws {
        let file = ASCMHLFileInput(
            path: "clip.mov",
            size: 4,
            hash: XXHash64.hash(Data("clip".utf8)),
            modificationDate: Date(timeIntervalSince1970: 1_704_164_645)
        )
        let generation = ASCMHLHistoryGeneration(
            chainEntry: ASCMHLChainEntry(sequence: 1, path: "0001_clip.mhl", c4: "expected-c4"),
            records: [],
            actualC4: "actual-c4"
        )
        let history = ASCMHLHistorySnapshot(
            generations: [generation],
            latestXXH64ByPath: ["clip.mov": ChecksumLog.hashString(file.hash)],
            allFilePaths: ["clip.mov"],
            pathsWithOtherHashesOnly: []
        )

        do {
            _ = try ASCMHLHistoryVerifier.verify(files: [file], history: history)
            Issue.record("Expected a manifest integrity mismatch to fail.")
        } catch let TransferError.ascMHLHistoryIntegrityMismatch(path, expected, actual) {
            #expect(path == "0001_clip.mhl")
            #expect(expected == "expected-c4")
            #expect(actual == "actual-c4")
        }
    }
}
