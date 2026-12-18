import SwiftUI

struct TransferRow: View {
    let sourceName: String
    let destination: DriveInfo
    let progress: TransferProgress?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 32))
                .foregroundColor(.blue)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(sourceName)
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
        }
    }
}
