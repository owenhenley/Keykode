import Foundation
import Testing
@testable import Keykode

@Suite
struct TransferTimeEstimatorTests {
    @Test func estimateWaitsForThreeSecondsAndOnePercentProgress() throws {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 0.02, at: start.addingTimeInterval(2))

        #expect(estimator.remaining(at: start.addingTimeInterval(2)) == nil)

        estimator.record(fraction: 0.03, at: start.addingTimeInterval(3))
        let remaining = try #require(estimator.remaining(at: start.addingTimeInterval(3)))
        #expect(abs(remaining - 97) < 0.001)
    }

    @Test func zeroProgressHasNoEstimate() {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 0, at: start.addingTimeInterval(10))

        #expect(estimator.remaining(at: start.addingTimeInterval(10)) == nil)
    }

    @Test func steadyOnePercentPerSecondProducesExpectedRemainingTime() throws {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 0.03, at: start.addingTimeInterval(3))

        let remaining = try #require(estimator.remaining(at: start.addingTimeInterval(3)))
        #expect(abs(remaining - 97) < 0.001)
    }

    @Test func estimateTracksTheRecentRateAfterASpeedChange() throws {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 0.10, at: start.addingTimeInterval(10))
        estimator.record(fraction: 0.20, at: start.addingTimeInterval(20))
        estimator.record(fraction: 0.21, at: start.addingTimeInterval(30))

        let remaining = try #require(estimator.remaining(at: start.addingTimeInterval(30)))
        #expect(abs(remaining - 790) < 0.001)
    }

    @Test func oneRecentSampleFallsBackToSinceStartRate() throws {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 0.10, at: start.addingTimeInterval(20))

        let remaining = try #require(estimator.remaining(at: start.addingTimeInterval(20)))
        #expect(abs(remaining - 180) < 0.001)
    }

    @Test func completedFractionHasNoRemainingEstimate() {
        let start = Date(timeIntervalSince1970: 0)
        var estimator = TransferTimeEstimator()
        estimator.record(fraction: 0, at: start)
        estimator.record(fraction: 1, at: start.addingTimeInterval(10))

        #expect(estimator.remaining(at: start.addingTimeInterval(10)) == nil)
    }

    @Test func workFractionAveragesTransferAndVerificationAcrossDestinations() {
        let first = makeTransferProgress(
            transferBytes: 20,
            totalBytes: 100,
            verificationBytes: 40
        )
        let second = makeTransferProgress(
            transferBytes: 100,
            totalBytes: 100,
            verificationBytes: 60
        )

        #expect(TransferTimeEstimator.workFraction([:]) == 0)
        #expect(abs(TransferTimeEstimator.workFraction([0: first]) - 0.3) < 0.001)
        #expect(abs(TransferTimeEstimator.workFraction([0: first, 1: second]) - 0.55) < 0.001)
    }

    @Test func formatsEveryRemainingTimeRange() {
        #expect(TransferTimeEstimator.format(59) == "Less than a minute left")
        #expect(TransferTimeEstimator.format(60) == "About 1 min left")
        #expect(TransferTimeEstimator.format(3_661) == "About 1 hr 2 min left")
    }
}
