import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct AppKitMenuBarStatusItemTests {
    @Test func adapterUpdatesStateTooltipActivationAndRemovesStatusItem() throws {
        let application = NSApplication.shared
        let factory = AppKitMenuBarStatusItemFactory()
        let item = try #require(factory.makeStatusItem() as? AppKitMenuBarStatusItem)
        var activationCount = 0
        defer { factory.removeStatusItem(item) }

        #expect(item.state == .idle)
        item.toolTip = "Keykode transfer status"
        #expect(item.toolTip == "Keykode transfer status")
        item.state = .transferring
        #expect(item.state == .transferring)
        let button = try #require(item.statusButton)
        item.progressPercent = 42
        #expect(button.title == " 42%")
        #expect(button.imagePosition == .imageLeft)

        item.progressPercent = nil
        #expect(button.title == "")
        #expect(button.imagePosition == .imageOnly)

        item.state = .completed
        #expect(item.state == .completed)

        item.onActivate = { activationCount += 1 }
        #expect(application.sendAction(NSSelectorFromString("activate"), to: item, from: nil))
        #expect(activationCount == 1)

        item.state = .idle
        #expect(item.state == .idle)
        factory.removeStatusItem(FakeMenuBarStatusItem())
    }
}

@MainActor
private final class FakeMenuBarStatusItem: MenuBarStatusItem {
    var state: MenuBarIconState = .idle
    var progressPercent: Int?
    var toolTip: String?
    var onActivate: (() -> Void)?
}
