import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct MenuBarTests {
    @Test func progressPercentUsesOverallVerificationProgress() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory, panelPresenter: FakeMenuBarPanelPresenter())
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

    @Test func itemExpansionShowsAndHidesPanel() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let panelPresenter = FakeMenuBarPanelPresenter()
        let controller = MenuBarController(factory: factory, panelPresenter: panelPresenter)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        let anchor = CGRect(x: 420, y: 800, width: 22, height: 22)
        let anchorWindow = NSObject()
        item.anchorFrame = anchor
        item.anchorWindow = anchorWindow
        item.onExpand?()

        #expect(panelPresenter.showCount == 1)
        #expect(panelPresenter.lastAnchor == anchor)
        #expect(panelPresenter.lastExcludedWindow === anchorWindow)

        item.onCollapse?()
        #expect(panelPresenter.hideCount == 1)
    }

    @Test func disablingWhileExpandedEndsSessionAndHidesPanel() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let panelPresenter = FakeMenuBarPanelPresenter()
        let controller = MenuBarController(factory: factory, panelPresenter: panelPresenter)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        item.onExpand?()
        controller.setEnabled(false)

        #expect(item.endExpandedInterfaceCount == 1)
        #expect(panelPresenter.hideCount == 1)
    }

    @Test func resetClearsProgressPercent() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let controller = MenuBarController(factory: factory, panelPresenter: FakeMenuBarPanelPresenter())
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
        let controller = MenuBarController(factory: factory, panelPresenter: FakeMenuBarPanelPresenter())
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
        let panelPresenter = FakeMenuBarPanelPresenter()
        let controller = MenuBarController(factory: factory, panelPresenter: panelPresenter)

        #expect(!controller.isEnabled)
        #expect(factory.createCount == 0)
        controller.setEnabled(true)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        #expect(controller.isEnabled)
        #expect(factory.createCount == 1)
        #expect(item.state == .idle)
        #expect(item.toolTip == "Keykode - Open")
        item.onExpand?()
        #expect(panelPresenter.showCount == 1)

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

    @Test func statusItemCollapseCallbackHidesPanel() throws {
        let factory = FakeMenuBarStatusItemFactory()
        let panelPresenter = FakeMenuBarPanelPresenter()
        let controller = MenuBarController(factory: factory, panelPresenter: panelPresenter)
        controller.setEnabled(true)

        let item = try #require(factory.item)
        item.onCollapse?()
        #expect(controller.isEnabled)
        #expect(factory.createCount == 1)
        #expect(panelPresenter.hideCount == 1)
    }
}

@MainActor
private final class FakeMenuBarStatusItem: MenuBarStatusItem {
    var state: MenuBarIconState = .idle
    var progressPercent: Int?
    var toolTip: String?
    var onExpand: (() -> Void)?
    var onCollapse: (() -> Void)?
    var anchorFrame: CGRect?
    var anchorWindow: AnyObject?
    private(set) var endExpandedInterfaceCount = 0

    func endExpandedInterface() {
        endExpandedInterfaceCount += 1
        onCollapse?()
    }
}

@MainActor
private final class FakeMenuBarPanelPresenter: MenuBarPanelPresenting {
    private(set) var showCount = 0
    private(set) var hideCount = 0
    private(set) var lastAnchor: CGRect?
    private(set) var lastExcludedWindow: AnyObject?

    func show(anchor: CGRect?, excludingWindow: AnyObject?) {
        showCount += 1
        lastAnchor = anchor
        lastExcludedWindow = excludingWindow
    }

    func hide() {
        hideCount += 1
    }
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
