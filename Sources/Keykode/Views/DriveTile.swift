import SwiftUI

struct DriveTile: View {
    let drive: DriveInfo
    let isTransferring: Bool
    var isTargeted = false
    let onRemove: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: drive.isDirectory ? "folder.fill" : "film.fill")
                .font(.system(size: 56))
                .foregroundColor(.blue)

            Text(drive.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(8)
                .frame(maxWidth: .infinity)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )

            if drive.size > 0 {
                Text(formatBytes(drive.size))
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 180)
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(isTargeted ? 0.1 : 0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                )
        }
        .overlay(alignment: .topTrailing) {
            if !isTransferring {
                Button(action: onRemove) {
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
    var subtitle: String? = nil
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.plus")
                .font(.system(size: 28))
                .foregroundColor(.gray)

            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 180)
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(isTargeted ? 0.1 : 0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            isTargeted ? Color.green : Color.white.opacity(0.2),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6])
                        )
                )
        }
        .contentShape(Rectangle())
    }
}
