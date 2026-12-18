import Testing
@testable import Keykode

@Suite
@MainActor
struct MenuBarTests {
    @Test func overallProgressIsZeroForNoDestinations() {
        #expect(MenuBarController.overallProgress([:]) == 0)
    }

    @Test func overallProgressAveragesDestinationVerificationProgress() {
        let progress = [
            0: makeTransferProgress(totalBytes: 100, verificationBytes: 25),
            1: makeTransferProgress(totalBytes: 100, verificationBytes: 75)
        ]

        #expect(MenuBarController.overallProgress(progress) == 0.5)
    }

    @Test func overallProgressIsOneWhenAllDestinationsAreComplete() {
        let progress = [
            0: makeTransferProgress(totalBytes: 10, verificationBytes: 10, state: .completed),
            1: makeTransferProgress(totalBytes: 25, verificationBytes: 25, state: .completed)
        ]

        #expect(MenuBarController.overallProgress(progress) == 1)
    }

    @Test func progressPercentUsesOverallVerificationProgress() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory)
        controller.setEnabled(true)
        let item = try #require(factory.item)

        #expect(item.progressPercent == nil)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 1, state: .verifying)],
            destinationCount: 1
        )
        #expect(item.progressPercent == 1)

        controller.updateProgress(
            [
                0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 250, state: .verifying),
                1: makeTransferProgress(totalBytes: 1_000, verificationBytes: 750, state: .verifying),
            ],
            destinationCount: 2
        )
        #expect(item.progressPercent == 50)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 999, state: .verifying)],
            destinationCount: 1
        )
        #expect(item.progressPercent == 99)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 1_000, verificationBytes: 1_000, state: .completed)],
            destinationCount: 1
        )
        #expect(item.state == .completed)
        #expect(item.progressPercent == 100)
    }

    @Test func resetClearsProgressPercent() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory)
        controller.setEnabled(true)
        let item = try #require(factory.item)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 50, state: .verifying)],
            destinationCount: 1
        )
        #expect(item.progressPercent == 50)

        controller.reset()
        #expect(item.state == .idle)
        #expect(item.progressPercent == nil)
    }

    @Test func zeroDestinationsClearProgressPercent() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory)
        controller.setEnabled(true)
        let item = try #require(factory.item)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 50, state: .verifying)],
            destinationCount: 1
        )
        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 50, state: .verifying)],
            destinationCount: 0
        )

        #expect(item.state == .idle)
        #expect(item.progressPercent == nil)
    }

    @Test func settingCreatesAndRemovesStatusItemAndProgressControlsItsState() throws {
        let factory = FakeMenuBarStatusItemFactory()
        var activated = false
        let controller = MenuBarController(factory: factory) {
            activated = true
        }

        #expect(!controller.isEnabled)
        #expect(factory.createCount == 0)
        controller.setEnabled(true)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        #expect(controller.isEnabled)
        #expect(factory.createCount == 1)
        #expect(item.state == .idle)
        #expect(item.toolTip == "Keykode - Toggle window")
        item.onActivate?()
        #expect(activated)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 25, state: .verifying)],
            destinationCount: 1
        )
        #expect(item.state == .transferring)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 100, state: .completed)],
            destinationCount: 1
        )
        #expect(item.state == .completed)

        controller.updateProgress(
            [0: makeTransferProgress(totalBytes: 100, verificationBytes: 0)],
            destinationCount: 1
        )
        #expect(item.state == .idle)
        #expect(item.progressPercent == nil)

        controller.updateProgress([:], destinationCount: 0)
        #expect(item.state == .idle)
        #expect(item.progressPercent == nil)

        controller.setEnabled(false)
        controller.setEnabled(false)
        #expect(!controller.isEnabled)
        #expect(factory.removeCount == 1)
    }

    @Test func defaultActivationHandlerIsSafeToInvoke() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        item.onActivate?()
        #expect(controller.isEnabled)
        #expect(factory.createCount == 1)
    }
}

@MainActor
private final class FakeMenuBarStatusItem: MenuBarStatusItem {
    var state: MenuBarIconState = .idle
    var progressPercent: Int?
    var toolTip: String?
    var onActivate: (() -> Void)?
}

@MainActor
private final class FakeMenuBarStatusItemFactory: MenuBarStatusItemFactory {
    private(set) var createCount = 0
    private(set) var removeCount = 0
    private(set) var item: FakeMenuBarStatusItem?

    func makeStatusItem() -> any MenuBarStatusItem {
        createCount += 1
        let item = FakeMenuBarStatusItem()
        self.item = item
        return item
    }

    func removeStatusItem(_ item: any MenuBarStatusItem) {
        guard let item = item as? FakeMenuBarStatusItem, item === self.item else { return }
        removeCount += 1
    }
}
