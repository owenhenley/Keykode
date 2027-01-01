import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct MenuBarIconRendererTests {
    @Test func imageIsATemplateWithExpectedSizeAndDescription() throws {
        let image = MenuBarIconRenderer.image(
            for: .idle,
            accessibilityDescription: "Keykode - Idle"
        )

        #expect(image.size == MenuBarIconRenderer.size)
        #expect(image.isTemplate)
        #expect(image.accessibilityDescription == "Keykode - Idle")
    }

    @Test func idleIconIsMonochromeWithTransparentCutOuts() throws {
        let pixels = try renderedPixels(for: .idle)

        #expect(pixels.count(where: isInk) > 0)
        #expect(pixels.count(where: { $0.alpha < 0.05 }) > 0)
        #expect(pixels.allSatisfy(isAchromatic))
    }

    @Test func transferringUsesTheIdleArtwork() throws {
        let idle = try renderedPixels(for: .idle)
        let transferring = try renderedPixels(for: .transferring)

        #expect(idle == transferring)
    }

    @Test func completedIconIsFilledAndVisiblyDifferentFromIdle() throws {
        let idle = try renderedPixels(for: .idle)
        let completed = try renderedPixels(for: .completed)

        #expect(idle != completed)
        #expect(completed.count(where: isInk) > idle.count(where: isInk))
        #expect(completed.allSatisfy(isAchromatic))
    }

    private func renderedPixels(for state: MenuBarIconState) throws -> [RGBA] {
        _ = NSApplication.shared
        let pixels = 72
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: pixels * 4,
            bitsPerPixel: 32
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: pixels, height: pixels).fill()
        MenuBarIconRenderer.image(for: state, accessibilityDescription: "")
            .draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()

        let data = try #require(rep.bitmapData)
        let bytes = Array(UnsafeBufferPointer(start: data, count: rep.bytesPerRow * pixels))
        return stride(from: 0, to: bytes.count, by: 4).map { offset in
            RGBA(
                red: Double(bytes[offset]) / 255,
                green: Double(bytes[offset + 1]) / 255,
                blue: Double(bytes[offset + 2]) / 255,
                alpha: Double(bytes[offset + 3]) / 255
            )
        }
    }

    private func isInk(_ pixel: RGBA) -> Bool {
        pixel.red < 0.1 && pixel.green < 0.1 && pixel.blue < 0.1 && pixel.alpha > 0.9
    }

    private func isAchromatic(_ pixel: RGBA) -> Bool {
        abs(pixel.red - pixel.green) < 0.02
            && abs(pixel.green - pixel.blue) < 0.02
            && abs(pixel.red - pixel.blue) < 0.02
    }

    private struct RGBA: Equatable {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double
    }
}
