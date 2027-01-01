import AppKit
import SwiftUI

@MainActor
struct MountedDriveRow: View {
    let drive: DriveInfo
    let canAddSource: Bool
    let canAddDestination: Bool
    let onAddSource: () -> Void
    let onAddDestination: () -> Void
    let onOpenInFinder: @MainActor (DriveInfo) -> Void
    var eject: @MainActor (URL) -> Void = {
        try? NSWorkspace.shared.unmountAndEjectDevice(at: $0)
    }
    var driveInfoWidth: CGFloat? = nil

    private static let nameFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let statsFont = NSFont.systemFont(ofSize: 11)
    private static let iconWidth: CGFloat = 28
    private static let iconToTextSpacing: CGFloat = 12

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: drive.symbolName)
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(drive.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                        Text(capacityText)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    openDriveInFinder()
                }
                .help("Double-click to open in Finder")
                .accessibilityIdentifier("mountedDriveOpenInFinderTarget")
                .frame(width: driveInfoWidth, alignment: .leading)

                Button(action: openDriveInFinder) {
                    Text("Open in Finder")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mountedDriveOpenInFinderButton")
                .accessibilityLabel("Open \(drive.name) in Finder")
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Button(action: onAddSource) {
                    Text("Source")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canAddSource)
                .opacity(canAddSource ? 1 : 0.35)
                .accessibilityIdentifier("mountedDriveAddSourceButton")
                .accessibilityLabel("Use \(drive.name) as source")

                Button(action: onAddDestination) {
                    Text("Destination")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canAddDestination)
                .opacity(canAddDestination ? 1 : 0.35)
                .accessibilityIdentifier("mountedDriveAddDestinationButton")
                .accessibilityLabel("Use \(drive.name) as destination")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onDrag {
            NSItemProvider(object: drive.url as NSURL)
        }
        .contextMenu {
            if contextMenuIncludesEject {
                Button(action: ejectDrive) {
                    Label("Eject", systemImage: "eject")
                }
                .accessibilityIdentifier("mountedDriveEjectButton")
            }
        }
    }

    func openDriveInFinder() {
        onOpenInFinder(drive)
    }

    func ejectDrive() {
        eject(drive.url)
    }

    var contextMenuIncludesEject: Bool {
        drive.isVolume
    }

    static func driveInfoWidth(for drive: DriveInfo) -> CGFloat {
        let nameWidth = textWidth(drive.name, font: nameFont)
        let statsWidth = textWidth(capacityText(for: drive), font: statsFont)
        return iconWidth + iconToTextSpacing + max(nameWidth, statsWidth) + 2
    }

    private static func textWidth(_ text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private var capacityText: String {
        Self.capacityText(for: drive)
    }

    private static func capacityText(for drive: DriveInfo) -> String {
        if drive.totalSize > 0, drive.availableSize > 0 {
            return "\(formatBytes(drive.availableSize)) free of \(formatBytes(drive.totalSize))"
        }
        if drive.size > 0 {
            return formatBytes(drive.size)
        }
        return "Mounted drive"
    }

    private static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
