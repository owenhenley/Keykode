import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct DockProgressControllerTests {
    @Test func progressShowsOverallWorkAcrossCopyAndVerification() {
        let presenter = FakeDockProgressPresenter()
        let controller = DockProgressController(presenter: presenter)

        controller.updateProgress(
            [0: makeTransferProgress(transferBytes: 500, totalBytes: 1_000, state: .transferring)],
            destinationCount: 1
        )
        #expect(presenter.shownProgress == [0.25])

        controller.updateProgress(
            [
                0: makeTransferProgress(
                    transferBytes: 1_000,
                    totalBytes: 1_000,
                    verificationBytes: 250,
                    state: .verifying
                ),
                1: makeTransferProgress(
                    transferBytes: 1_000,
                    totalBytes: 1_000,
                    verificationBytes: 750,
                    state: .verifying
                ),
            ],
            destinationCount: 2
        )
        #expect(presenter.shownProgress == [0.25, 0.75])

        controller.updateProgress(
            [
                0: makeTransferProgress(
                    transferBytes: 1_000,
                    totalBytes: 1_000,
                    verificationBytes: 1_000,
                    state: .completed
                ),
            ],
            destinationCount: 1
        )
        #expect(presenter.shownProgress == [0.25, 0.75, 1])
        #expect(presenter.clearCount == 0)
    }

    @Test func transferStartShowsTheBarBeforeAnyBytesAreCopied() {
        let presenter = FakeDockProgressPresenter()
        let controller = DockProgressController(presenter: presenter)

        controller.updateProgress(
            [0: makeTransferProgress(transferBytes: 0, totalBytes: 1_000, state: .transferring)],
            destinationCount: 1
        )

        #expect(presenter.shownProgress == [0])
        #expect(presenter.clearCount == 0)
    }

    @Test func resetClearsShownProgressOnlyOnce() {
        let presenter = FakeDockProgressPresenter()
        let controller = DockProgressController(presenter: presenter)

        controller.updateProgress(
            [
                0: makeTransferProgress(
                    transferBytes: 500,
                    totalBytes: 1_000,
                    verificationBytes: 500,
                    state: .verifying
                ),
            ],
            destinationCount: 1
        )
        controller.reset()
        controller.reset()

        #expect(presenter.shownProgress == [0.5])
        #expect(presenter.clearCount == 1)
    }

    @Test func zeroDestinationsClearsShownProgress() {
        let presenter = FakeDockProgressPresenter()
        let controller = DockProgressController(presenter: presenter)

        controller.updateProgress(
            [
                0: makeTransferProgress(
                    transferBytes: 500,
                    totalBytes: 1_000,
                    verificationBytes: 500,
                    state: .verifying
                ),
            ],
            destinationCount: 1
        )
        controller.updateProgress(
            [
                0: makeTransferProgress(
                    transferBytes: 500,
                    totalBytes: 1_000,
                    verificationBytes: 500,
                    state: .verifying
                ),
            ],
            destinationCount: 0
        )

        #expect(presenter.shownProgress == [0.5])
        #expect(presenter.clearCount == 1)
    }
}

@MainActor
private final class FakeDockProgressPresenter: DockProgressPresenting {
    private(set) var shownProgress: [Double] = []
    private(set) var clearCount = 0

    func show(progress: Double) {
        shownProgress.append(progress)
    }

    func clear() {
        clearCount += 1
    }
}
