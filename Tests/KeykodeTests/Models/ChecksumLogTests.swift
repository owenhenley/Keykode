import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct ChecksumLogTests {
    @Test func logFilenameSanitizesSourceNameAndUsesSuccessOrFailureSuffix() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var components = DateComponents()
        components.year = 2024
        components.month = 1
        components.day = 2
        components.hour = 3
        components.minute = 4
        components.second = 5
        let date = calendar.date(from: components)!
        let sourceName = "a/b:c\\d?e*\nf"

        #expect(
            ChecksumLog.logFileName(sourceName: sourceName, date: date, success: true) ==
                "Keykode_a_b_c_d_e__f_20240102-030405_success.log"
        )
        #expect(
            ChecksumLog.logFileName(sourceName: sourceName, date: date, success: false) ==
                "Keykode_a_b_c_d_e__f_20240102-030405_failure.log"
        )
    }

    @Test func checksumMismatchFailedLineContainsBothHashes() {
        let failed = FailedChecksumFile(
            sourceRelativePath: "sample.mov",
            destinationRelativePath: "sample.mov",
            reason: "checksum mismatch",
            sourceHash: 0x0123456789abcdef,
            destinationHash: 0xfedcba9876543210
        )

        #expect(
            ChecksumLog.failedLine(failed) ==
                "sample.mov  checksum mismatch (source 0123456789abcdef destination fedcba9876543210)"
        )
    }

    @Test func renderedReportPreservesCoreMetadataWithoutLegacyASCMHLSection() {
        let report = ChecksumLog.render(
            sourcePath: "/source",
            destinationPath: "/destination",
            startedAt: Date(timeIntervalSince1970: 1_704_164_645),
            finishedAt: Date(timeIntervalSince1970: 1_704_164_655),
            success: true,
            folderLayoutMode: .original,
            verificationMode: .source,
            verified: [
                VerifiedChecksumFile(
                    hash: 0x0123456789abcdef,
                    size: 3,
                    sourceRelativePath: "clip.mov",
                    destinationRelativePath: "clip.mov"
                )
            ],
            failed: [],
            notTransferred: [],
            skipped: [],
            totalFiles: 1,
            totalBytes: 3,
            errorMessage: nil
        )

        #expect(report.contains("Result:       SUCCESS"))
        #expect(report.contains("Algorithm:    XXH64"))
        #expect(report.contains("Verification: Source (source read twice with XXH64; destination size checked)"))
        #expect(report.contains("Layout:       Original folder structure"))
        #expect(report.contains("Files:        1 of 1 verified"))
        #expect(report.contains("0123456789abcdef  3  clip.mov -> clip.mov"))
        #expect(!report.contains("ASC MHL"))
    }

    @Test func failedLineShowsDestinationPathAndOriginalSourcePath() {
        let failed = FailedChecksumFile(
            sourceRelativePath: "PRIVATE/CLIP.MP4",
            destinationRelativePath: "CARD/CLIP.MP4",
            reason: "cancelled: another destination failed",
            sourceHash: nil,
            destinationHash: nil
        )

        #expect(
            ChecksumLog.failedLine(failed) ==
                "CARD/CLIP.MP4  (from PRIVATE/CLIP.MP4)  cancelled: another destination failed"
        )
    }
}
