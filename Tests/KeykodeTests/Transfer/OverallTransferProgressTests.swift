import Testing
@testable import Keykode

@Suite
@MainActor
struct OverallTransferProgressTests {
    @Test func emptyProgressIsZero() {
        let progress = OverallTransferProgress()
        #expect(progress.fractionCompleted == 0)
    }

    @Test func halfVerificationIsHalfComplete() {
        let progress = OverallTransferProgress()
        progress.update([
            0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 500, state: .verifying)
        ])
        #expect(progress.fractionCompleted == 0.5)
    }

    @Test func allDestinationsVerifiedIsComplete() {
        let progress = OverallTransferProgress()
        progress.update([
            0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 1_000, state: .completed),
            1: makeTransferProgress(totalBytes: 1_000, verificationBytes: 1_000, state: .completed),
        ])
        #expect(progress.fractionCompleted == 1)
    }

    @Test func zeroTotalBytesIsZero() {
        let progress = OverallTransferProgress()
        progress.update([
            0: makeTransferProgress(totalBytes: 0, verificationBytes: 0, state: .verifying)
        ])
        #expect(progress.fractionCompleted == 0)
    }

    @Test func resetClearsProgress() {
        let progress = OverallTransferProgress()
        progress.update([
            0: makeTransferProgress(totalBytes: 100, verificationBytes: 50, state: .verifying)
        ])
        progress.reset()
        #expect(progress.fractionCompleted == 0)
    }
}
