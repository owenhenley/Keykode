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
        let button = try #require(item.statusButton)
        let idleImage = try #require(button.image)
        #expect(idleImage.isTemplate)
        #expect(idleImage.size == MenuBarIconRenderer.size)
        #expect(idleImage.accessibilityDescription == "Keykode")

        item.toolTip = "Keykode transfer status"
        #expect(item.toolTip == "Keykode transfer status")
        item.state = .transferring
        #expect(item.state == .transferring)
        item.progressPercent = 42
        #expect(button.title == " 42%")
        #expect(button.imagePosition == .imageLeft)
        #expect(button.image?.accessibilityDescription == "Keykode - Transferring 42%")

        item.progressPercent = nil
        #expect(button.title == "")
        #expect(button.imagePosition == .imageOnly)
        #expect(button.image?.accessibilityDescription == "Keykode - Transferring")

        item.state = .completed
        #expect(item.state == .completed)
        #expect(button.image?.accessibilityDescription == "Keykode - Complete")

        item.state = .idle
        #expect(item.state == .idle)
        #expect(button.image?.accessibilityDescription == "Keykode")
    }
}
