// Generates a temporary app icon (CFexpress Type A card) as a 1024x1024 PNG.
// Usage: swift scripts/make_icon.swift <output.png>
import AppKit

let size = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let cardBody = color(0x4A4A4E)
let cardBodyDeep = color(0x2C2C2F)
let cardEdge = color(0x6E6E73)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("Could not create bitmap") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Dark gray rounded-square background (macOS icon grid: 824pt body, 100pt inset)
let bgRect = NSRect(x: 100, y: 100, width: 824, height: 824)
let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.shadowBlurRadius = 28
shadow.set()
color(0x2C2C2E).setFill()
bgPath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(starting: color(0x3A3A3C), ending: color(0x1C1C1E))!.draw(in: bgPath, angle: -90)

// CFexpress Type A card body: portrait rounded rectangle with small notches on both sides
let card = NSRect(x: 302, y: 212, width: 420, height: 600)
let cardPath = NSBezierPath(roundedRect: card, xRadius: 34, yRadius: 34)
for notchY in [card.maxY - 110, card.minY + 70] {
    for notchX in [card.minX - 1, card.maxX - 13] {
        cardPath.append(NSBezierPath(roundedRect: NSRect(x: notchX, y: notchY, width: 14, height: 40), xRadius: 4, yRadius: 4).reversed)
    }
}

NSGraphicsContext.saveGraphicsState()
let cardShadow = NSShadow()
cardShadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
cardShadow.shadowOffset = NSSize(width: 0, height: -10)
cardShadow.shadowBlurRadius = 24
cardShadow.set()
cardBody.setFill()
cardPath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(starting: cardBody, ending: cardBodyDeep)!.draw(in: cardPath, angle: -90)
cardEdge.setStroke()
cardPath.lineWidth = 5
cardPath.stroke()

// Recessed inner face
let face = card.insetBy(dx: 26, dy: 26)
let facePath = NSBezierPath(roundedRect: face, xRadius: 18, yRadius: 18)
NSGradient(starting: cardBodyDeep, ending: color(0x1C1C1E))!.draw(in: facePath, angle: -90)
cardEdge.withAlphaComponent(0.6).setStroke()
facePath.lineWidth = 3
facePath.stroke()

// Insertion-direction triangle, top right
let tri = NSBezierPath()
let triCenter = NSPoint(x: face.maxX - 46, y: face.maxY - 46)
tri.move(to: NSPoint(x: triCenter.x, y: triCenter.y + 20))
tri.line(to: NSPoint(x: triCenter.x - 18, y: triCenter.y - 13))
tri.line(to: NSPoint(x: triCenter.x + 18, y: triCenter.y - 13))
tri.close()
color(0xFBB81B).setStroke()
tri.lineWidth = 4
tri.lineJoinStyle = .round
tri.stroke()

// Label band across the upper face
let band = NSRect(x: face.minX + 30, y: face.maxY - 205, width: face.width - 60, height: 90)
let bandPath = NSBezierPath(roundedRect: band, xRadius: 8, yRadius: 8)
NSGradient(starting: color(0xFBB81B), ending: color(0xEFA70C))!.draw(in: bandPath, angle: -90)

// Plain label area below the band
let label = NSRect(x: face.minX + 30, y: face.minY + 40, width: face.width - 60, height: band.minY - face.minY - 70)
let labelPath = NSBezierPath(roundedRect: label, xRadius: 8, yRadius: 8)
color(0x252527).setFill()
labelPath.fill()

// "KEYKODE" wordmark centred on the card
let wordmark = NSAttributedString(string: "KEYKODE", attributes: [
    .font: NSFont.systemFont(ofSize: 54, weight: .heavy),
    .foregroundColor: color(0xFBB81B),
    .kern: 3
])
let wordmarkSize = wordmark.size()
wordmark.draw(at: NSPoint(x: card.midX - wordmarkSize.width / 2, y: label.midY - wordmarkSize.height / 2))

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG encode failed") }
try png.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
