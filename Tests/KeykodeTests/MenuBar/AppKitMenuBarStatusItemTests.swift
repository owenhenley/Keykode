import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct AppKitMenuBarStatusItemTests {
    @Test func adapterUpdatesStateTooltipAndProgressText() throws {
        let factory = AppKitMenuBarStatusItemFactory()
        let item = try #require(factory.makeStatusItem() as? AppKitMenuBarStatusItem)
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

        item.state = .idle
        #expect(item.state == .idle)
    }
}
