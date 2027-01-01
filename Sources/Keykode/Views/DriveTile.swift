import AppKit
import SwiftUI

@MainActor
struct DriveTile: View {
    let drive: DriveInfo
    let isTransferring: Bool
    var isTargeted = false
    let onRemove: () -> Void
    var reveal: @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    var eject: @MainActor (URL) -> Void = {
        try? NSWorkspace.shared.unmountAndEjectDevice(at: $0)
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: drive.symbolName)
                .font(.system(size: 36, weight: .light))
                .foregroundColor(.white.opacity(0.75))

            Text(drive.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(6)
                .frame(maxWidth: .infinity)

            if drive.size > 0 {
                Text(formatBytes(drive.size))
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 124)
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(isTargeted ? 0.1 : 0.03))
        }
        .overlay(alignment: .topTrailing) {
            if !isTransferring {
            Button(action: removeDrive) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("removeDriveButton")
                .padding(8)
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(action: revealDriveInFinder) {
                Label("Reveal in Finder", systemImage: "folder")
            }
            if contextMenuIncludesEject {
                Button(action: ejectDrive) {
                    Label("Eject", systemImage: "eject")
                }
            }
            if contextMenuIncludesRemove {
                Button(role: .destructive, action: removeDrive) {
                    Label("Remove", systemImage: "trash")
                }
            }
        }
    }

    func revealDriveInFinder() {
        reveal(drive.url)
    }

    func ejectDrive() {
        eject(drive.url)
    }

    func removeDrive() {
        onRemove()
    }

    var contextMenuIncludesEject: Bool {
        !isTransferring
    }

    var contextMenuIncludesRemove: Bool {
        !isTransferring
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

struct DropTilePlaceholder: View {
    let title: String
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "externaldrive.badge.plus")
                .font(.system(size: 24))
                .foregroundColor(isTargeted ? .green : .gray)

            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(isTargeted ? .green : .white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 124)
        .padding(10)
        .contentShape(Rectangle())
    }
}
