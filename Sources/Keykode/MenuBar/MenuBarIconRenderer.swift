import AppKit

/// Draws a monochrome template version of the app icon (a CFexpress card with
/// side notches, label band and insertion triangle) for the menu bar status
/// item. Template images let macOS render the icon black or white to match the
/// menu bar, with transparent cut-outs instead of colour or text.
enum MenuBarIconRenderer {
    static let size = NSSize(width: 18, height: 18)

    static func image(for state: MenuBarIconState, accessibilityDescription: String) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            draw(in: rect, state: state)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    private static func draw(in rect: NSRect, state: MenuBarIconState) {
        let design: CGFloat = 18
        let scale = min(rect.width, rect.height) / design
        guard scale > 0 else { return }
        let origin = NSPoint(
            x: rect.midX - design * scale / 2,
            y: rect.midY - design * scale / 2
        )

        let cardHeight: CGFloat = 17 * scale
        let cardWidth = cardHeight * 420 / 600
        let card = NSRect(
            x: origin.x + (design * scale - cardWidth) / 2,
            y: origin.y + (design * scale - cardHeight) / 2,
            width: cardWidth,
            height: cardHeight
        )
        let unit = card.height / 600
        let isCompleted = state == .completed

        // Card silhouette with side notches.
        let cardPath = NSBezierPath(roundedRect: card, xRadius: 34 * unit, yRadius: 34 * unit)
        for notchY in [card.maxY - 110 * unit, card.minY + 70 * unit] {
            for notchX in [card.minX - 1 * unit, card.maxX - 13 * unit] {
                let notch = NSBezierPath(
                    roundedRect: NSRect(x: notchX, y: notchY, width: 14 * unit, height: 40 * unit),
                    xRadius: 4 * unit,
                    yRadius: 4 * unit
                )
                cardPath.append(notch.reversed)
            }
        }

        // Inner face (transparent on the idle card, leaving a frame).
        let faceInset = max(1.05, 26 * unit)
        let face = card.insetBy(dx: faceInset, dy: faceInset)
        let facePath = NSBezierPath(roundedRect: face, xRadius: 18 * unit, yRadius: 18 * unit)

        // Upper label band.
        let band = NSRect(
            x: face.minX + 30 * unit,
            y: face.maxY - 205 * unit,
            width: face.width - 60 * unit,
            height: 90 * unit
        )
        let bandPath = NSBezierPath(roundedRect: band, xRadius: 8 * unit, yRadius: 8 * unit)

        // Insertion-direction triangle, top right.
        let triCenter = NSPoint(x: face.maxX - 46 * unit, y: face.maxY - 46 * unit)
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: triCenter.x, y: triCenter.y + 20 * unit))
        tri.line(to: NSPoint(x: triCenter.x - 18 * unit, y: triCenter.y - 13 * unit))
        tri.line(to: NSPoint(x: triCenter.x + 18 * unit, y: triCenter.y - 13 * unit))
        tri.close()

        NSColor.black.setFill()
        NSColor.black.setStroke()

        if isCompleted {
            // Filled card: solid silhouette with the band and triangle cut out.
            let filled = NSBezierPath()
            filled.append(cardPath)
            filled.append(bandPath.reversed)
            filled.append(tri.reversed)
            filled.fill()
        } else {
            // Outlined card: frame around a transparent face, band and triangle drawn.
            let frame = NSBezierPath()
            frame.append(cardPath)
            frame.append(facePath.reversed)
            frame.fill()

            bandPath.fill()

            tri.lineWidth = max(0.7, 4 * unit)
            tri.lineJoinStyle = .round
            tri.stroke()
        }
    }
}
