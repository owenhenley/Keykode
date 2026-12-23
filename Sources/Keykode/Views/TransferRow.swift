import AppKit
import SwiftUI

@MainActor
struct TransferRow: View {
    let source: DriveInfo
    let destination: DriveInfo
    let progress: TransferProgress?
    var reveal: @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: source.symbolName)
                .font(.system(size: 26, weight: .light))
                .foregroundColor(.white.opacity(0.75))

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(source.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.4))
                    Text(destination.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(destination.path)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.4))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                TransferProgressBar(
                    transferProgress: progress?.transferProgress ?? 0,
                    verificationProgress: progress?.verificationProgress ?? 0,
                    state: progress?.state ?? .transferring,
                    showState: false
                )

                HStack {
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))

                    Spacer()

                    if let progress {
                        let totalFiles = max(progress.totalFiles, 0)
                        let currentFile = min(max(progress.currentFileIndex + 1, 0), totalFiles)
                        Text("\(currentFile) of \(totalFiles) files")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
            }
        }
        .padding(.vertical, 14)
        .contextMenu {
            Button(action: revealInFinder) {
                Label("Reveal in Finder", systemImage: "folder")
            }
        }
    }

    static func revealURL(
        source: DriveInfo,
        destination: DriveInfo,
        fileManager: FileManager = .default
    ) -> URL {
        guard source.isDirectory else { return destination.url }
        let sourceFolder = destination.url.appendingPathComponent(source.name, isDirectory: true)
        return fileManager.fileExists(atPath: sourceFolder.path) ? sourceFolder : destination.url
    }

    func revealInFinder() {
        reveal(Self.revealURL(source: source, destination: destination))
    }

    private var statusText: String {
        guard let progress else { return "Ready" }
        switch progress.state {
        case .transferring:
            return "Transferring"
        case .verifying:
            return "Verifying"
        case .completed:
            return "Completed"
        case .failed:
            return "Failed"
        case .cancelled:
            return "Cancelled"
        }
    }
}
