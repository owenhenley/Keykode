import SwiftUI

@MainActor
final class MenuBarPanelViewState: ObservableObject {
    @Published private(set) var viewModel: TransferViewModel?

    func setViewModel(_ viewModel: TransferViewModel) {
        self.viewModel = viewModel
    }
}

@MainActor
struct MenuBarPanelView: View {
    @ObservedObject private var state: MenuBarPanelViewState
    private let onOpen: () -> Void
    private let onSettings: () -> Void
    private let onQuit: () -> Void
    private let onDismiss: () -> Void
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency

    init(
        viewModel: TransferViewModel,
        onOpen: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        onDismiss: @escaping () -> Void = {}
    ) {
        let state = MenuBarPanelViewState()
        state.setViewModel(viewModel)
        self.init(
            state: state,
            onOpen: onOpen,
            onSettings: onSettings,
            onQuit: onQuit,
            onDismiss: onDismiss
        )
    }

    init(
        state: MenuBarPanelViewState,
        onOpen: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        _state = ObservedObject(wrappedValue: state)
        self.onOpen = onOpen
        self.onSettings = onSettings
        self.onQuit = onQuit
        self.onDismiss = onDismiss
    }

    private static let panelCornerRadius: CGFloat = 20
    private static let controlCornerRadius: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let viewModel = state.viewModel {
                MenuBarPanelProgress(viewModel: viewModel)
            } else {
                noTransferText
            }

            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)

            VStack(spacing: 8) {
                Button {
                    onDismiss()
                    onOpen()
                } label: {
                    Text("Open \(AppInfo.name)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(white: 0.11))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: Self.controlCornerRadius, style: .continuous)
                                .fill(Color.kodakYellow)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("menuBarPanelOpenButton")

                HStack(spacing: 8) {
                    Button {
                        onDismiss()
                        onSettings()
                    } label: {
                        Text("Settings…")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: Self.controlCornerRadius, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("menuBarPanelSettingsButton")

                    Button {
                        onDismiss()
                        onQuit()
                    } label: {
                        Text("Quit \(AppInfo.name)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: Self.controlCornerRadius, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("menuBarPanelQuitButton")
                }
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius, style: .continuous)
                    .fill(AppChromeColors.modalOpaque)
            } else {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius, style: .continuous)
                    .fill(.regularMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: Self.panelCornerRadius, style: .continuous)
                            .fill(AppChromeColors.menuPanelOverlay)
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.panelCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Self.panelCornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .preferredColorScheme(.dark)
    }

    private var noTransferText: some View {
        Text("No transfer running")
            .font(.system(size: 12))
            .foregroundColor(.white.opacity(0.5))
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 12)
            .accessibilityIdentifier("menuBarPanelIdleText")
    }
}

@MainActor
private struct MenuBarPanelProgress: View {
    @ObservedObject var viewModel: TransferViewModel

    var body: some View {
        if viewModel.transferProgress.isEmpty {
            Text("No transfer running")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 12)
                .accessibilityIdentifier("menuBarPanelIdleText")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let overallPercent {
                    HStack {
                        Text("Overall")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Text(overallProgressText(for: overallPercent))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white)
                            .accessibilityIdentifier("menuBarPanelOverallPercent")
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(transferPairs.enumerated()), id: \.offset) { pairIndex, pair in
                        destinationRow(at: pairIndex, source: pair.source, destination: pair.destination)
                    }
                }
            }
            .accessibilityIdentifier("menuBarPanelProgress")
        }
    }

    private var transferPairs: [(source: DriveInfo, destination: DriveInfo)] {
        viewModel.sourceDrives.flatMap { source in
            viewModel.destinationDrives.map { destination in
                (source: source, destination: destination)
            }
        }
    }

    private var overallPercent: Int? {
        let progress = OverallTransferProgress()
        progress.update(viewModel.transferProgress)
        return MenuBarController.progressPercent(for: progress.fractionCompleted)
    }

    private func overallProgressText(for percent: Int) -> String {
        guard let remaining = viewModel.estimatedTimeRemaining else {
            return "\(percent)%"
        }
        return "\(percent)% · \(TransferTimeEstimator.format(remaining))"
    }

    private func destinationRow(
        at index: Int,
        source: DriveInfo,
        destination: DriveInfo
    ) -> some View {
        let progress = viewModel.transferProgress[index] ?? TransferProgress(
            totalFiles: 0,
            currentFileIndex: 0,
            transferBytes: 0,
            totalBytes: 0,
            verificationBytes: 0,
            state: .transferring
        )
        let percent = min(100, max(0, Int(progress.verificationProgress * 100)))
        let rowName = viewModel.sourceDrives.count > 1
            ? "\(source.name) → \(destination.name)"
            : destination.name

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(rowName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white)
                    .accessibilityIdentifier("menuBarPanelDestinationName.\(index)")
                Spacer()
                HStack(spacing: 4) {
                    Text(stateText(for: progress.state))
                        .foregroundColor(.white.opacity(0.5))
                        .accessibilityIdentifier("menuBarPanelDestinationState.\(index)")
                    Text("·")
                        .foregroundColor(.white.opacity(0.35))
                    Text("\(percent)%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                        .accessibilityIdentifier("menuBarPanelDestinationPercent.\(index)")
                }
                .font(.system(size: 11, weight: .medium))
            }

            TransferProgressBar(
                transferProgress: progress.transferProgress,
                verificationProgress: progress.verificationProgress,
                state: progress.state,
                showState: false
            )
            .accessibilityIdentifier("menuBarPanelDestinationProgress.\(index)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menuBarPanelDestination.\(index)")
    }

    private func stateText(for state: TransferState) -> String {
        switch state {
        case .transferring:
            "Transferring"
        case .verifying:
            "Verifying"
        case .completed:
            "Complete"
        case .failed:
            "Failed"
        case .cancelled:
            "Cancelled"
        }
    }
}
