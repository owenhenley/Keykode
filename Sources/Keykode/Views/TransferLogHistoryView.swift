import AppKit
import SwiftUI

@MainActor
struct TransferLogHistoryView: View {
    var revealInFinder: @MainActor (URL) -> Void = {
        NSWorkspace.shared.activateFileViewerSelecting([$0])
    }
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [TransferLogEntry]
    @State private var selectedID: String?

    init(
        store: any TransferLogHistoryStoring,
        revealInFinder: @escaping @MainActor (URL) -> Void = {
            NSWorkspace.shared.activateFileViewerSelecting([$0])
        }
    ) {
        let loaded = store.loadEntries()
        _entries = State(initialValue: loaded)
        _selectedID = State(initialValue: loaded.first?.id)
        self.revealInFinder = revealInFinder
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Transfer Log History")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .padding(.top, 20)
                .padding(.bottom, 16)

            if entries.isEmpty {
                emptyState
            } else {
                HStack(spacing: 0) {
                    historyList
                        .frame(width: 290)
                    Divider()
                        .overlay(Color.white.opacity(0.08))
                    detailPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()
                .overlay(Color.white.opacity(0.08))

            HStack(spacing: 10) {
                Button("Reveal in Finder") {
                    if let selectedEntry {
                        revealInFinder(selectedEntry.fileURL)
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
                .disabled(selectedEntry == nil)
                .opacity(selectedEntry == nil ? 0.35 : 1)
                .accessibilityIdentifier("transferLogHistoryRevealButton")

                Spacer()

                Button("Close") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(white: 0.11))
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.kodakYellow)
                )
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("transferLogHistoryCloseButton")
            }
            .padding(16)
        }
        .frame(width: 720, height: 520)
        .translucentWindowBackground(opaque: AppChromeColors.contentOpaque)
        .preferredColorScheme(.dark)
    }

    private var selectedEntry: TransferLogEntry? {
        entries.first { $0.id == selectedID }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 32, weight: .light))
                .foregroundColor(.white.opacity(0.35))
            Text("No transfer logs yet")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
            Text("Checksum reports will appear here after a transfer.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("transferLogHistoryEmptyState")
    }

    private var historyList: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(entries) { entry in
                    Button {
                        selectedID = entry.id
                    } label: {
                        historyRow(entry)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("transferLogHistoryRow.\(entry.fileName)")
                }
            }
            .padding(12)
        }
    }

    private func historyRow(_ entry: TransferLogEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.result == .success ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .font(.system(size: 14))
                .foregroundColor(entry.result == .success ? .verificationGreen : .red)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(entry.sourceName) → \(entry.destinationName)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 4) {
                    if let startedAt = entry.startedAt {
                        Text(Self.dateFormatter.string(from: startedAt))
                    }
                    if let verified = entry.filesVerified, let total = entry.totalFiles {
                        Text("· \(verified) of \(total) files")
                    }
                }
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.5))
                .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selectedID == entry.id ? Color.white.opacity(0.1) : Color.clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var detailPane: some View {
        if let selectedEntry {
            ScrollView([.vertical, .horizontal]) {
                Text(selectedEntry.contents)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .accessibilityIdentifier("transferLogHistoryDetail")
        } else {
            Text("Select a log to view its checksum report.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
