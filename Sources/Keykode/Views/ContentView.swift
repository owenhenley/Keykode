import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var viewModel: TransferViewModel
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency
    @State private var showingSourceImporter = false
    @State private var showingDestinationImporter = false

    var body: some View {
        HStack(spacing: 0) {
            sourcePanel
            transferPanel
            destinationsPanel
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .translucentWindowBackground(opaque: AppChromeColors.contentOpaque)
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .topTrailing) {
            Button(action: {
                viewModel.showingSettings = true
            }) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.6))
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
            .accessibilityIdentifier("settingsButton")
            .padding(.top, 10)
            .padding(.trailing, 14)
            .ignoresSafeArea(.container, edges: .top)
        }
        .overlay(alignment: .center) {
            if viewModel.showError {
                ErrorModal(
                    message: viewModel.errorMessage,
                    isPresented: $viewModel.showError
                )
            }
        }
        .sheet(isPresented: $viewModel.showingSettings) {
            SettingsView(sourceCount: viewModel.sourceDrives.count)
                .frame(width: 500, height: 600)
        }
    }

    private var sourcePanel: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    Text("Source")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)

                    if showsMultiSourceDirectFallbackNotice {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(.kodakYellow)
                            Text("Direct to destination is unavailable for multiple sources, so each source will go into its own folder.")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.75))
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                        .accessibilityIdentifier("multiSourceDirectFallbackNotice")
                    }

                    if viewModel.sourceDrives.isEmpty {
                        Spacer(minLength: 0)
                    }

                    ForEach(Array(viewModel.sourceDrives.enumerated()), id: \.element.id) { item in
                        DriveTile(
                            drive: item.element,
                            isTransferring: viewModel.isTransferring,
                            onRemove: { viewModel.removeSource(at: item.offset) }
                        )
                        .accessibilityIdentifier("sourceTile")
                    }

                    if showsSourceDropZone {
                        DriveDropZone(
                            title: "Drop source or browse",
                            directoriesOnly: false,
                            onBrowse: browseSources
                        ) {
                            viewModel.addSources($0)
                        }
                        .accessibilityIdentifier(
                            viewModel.sourceDrives.isEmpty ? "sourceTile" : "sourceDropZone"
                        )
                    }

                    if viewModel.sourceDrives.isEmpty {
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .padding(.top, 48)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 212)
        .frame(maxHeight: .infinity)
        .background(AppChromeColors.sidebar(reduceTransparency: reduceTransparency))
        .overlay(alignment: .top) {
            topEdgeFade
        }
        .contentShape(Rectangle())
        .onTapGesture {
            browseSources()
        }
        .fileImporter(
            isPresented: $showingSourceImporter,
            allowedContentTypes: [.folder, .movie, .video],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                viewModel.addSources(
                    DriveDropHandler.drives(from: urls, directoriesOnly: false)
                )
            }
        }
        .accessibilityIdentifier("sourcePanel")
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            guard !viewModel.isTransferring else { return false }
            return DriveDropHandler.loadAll(providers, directoriesOnly: false) {
                viewModel.addSources($0)
            }
        }
    }

    private func browseSources() {
        guard !viewModel.isTransferring,
              viewModel.sourceDrives.count < TransferViewModel.maxSources else { return }
        showingSourceImporter = true
    }

    private func browseDestinations() {
        guard !viewModel.isTransferring,
              viewModel.destinationDrives.count < TransferViewModel.maxDestinations else { return }
        showingDestinationImporter = true
    }

    private var topEdgeFade: some View {
        let color = AppChromeColors.sidebar(reduceTransparency: reduceTransparency)
        return LinearGradient(
            gradient: Gradient(stops: [
                .init(color: color, location: 0),
                .init(color: color, location: 0.35),
                .init(color: color.opacity(0), location: 1)
            ]),
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 48)
        .allowsHitTesting(false)
    }

    private var showsSourceDropZone: Bool {
        !viewModel.isTransferring &&
            viewModel.sourceDrives.count < TransferViewModel.maxSources
    }

    private var showsDestinationDropZone: Bool {
        !viewModel.isTransferring &&
            viewModel.destinationDrives.count < TransferViewModel.maxDestinations
    }

    private var showsMultiSourceDirectFallbackNotice: Bool {
        viewModel.sourceDrives.count > 1 &&
            viewModel.settings.folderLayoutMode == .collapsedToDestination
    }

    private var transferPanel: some View {
        VStack(spacing: 0) {
            Text(viewModel.isTransferring ? "Transfers" : "Mounted Drives")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
                .padding(.bottom, 12)

            if viewModel.isTransferring {
                ScrollView {
                    transferRows
                        .padding(.horizontal, 20)
                }
            } else {
                mountedDrivesList
            }

            HStack(spacing: 10) {
                Button(action: {
                    viewModel.startTransfer()
                }) {
                    HStack {
                        if viewModel.isTransferring {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(white: 0.11)))
                                .scaleEffect(0.8)
                            Text(transferButtonTitle)
                        } else {
                            Text("Start Transfer")
                        }
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(white: 0.11))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(viewModel.canTransfer ? Color.kodakYellow : Color.kodakYellow.opacity(0.3))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canTransfer || viewModel.isTransferring)
                .accessibilityIdentifier("startTransferButton")

                if viewModel.isTransferring {
                    Button {
                        viewModel.showingCancelConfirmation = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .help("Cancel transfer")
                    .accessibilityIdentifier("cancelTransferButton")
                }
            }
            .padding(20)
            .confirmationDialog(
                "Cancel transfer?",
                isPresented: $viewModel.showingCancelConfirmation,
                titleVisibility: .visible
            ) {
                Button("Cancel Transfer", role: .destructive) {
                    viewModel.cancelTransfer()
                }
                Button("Keep Transferring", role: .cancel) {}
            } message: {
                Text("Files already copied and verified stay on the destinations. The file in progress is removed.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppChromeColors.content(reduceTransparency: reduceTransparency))
    }

    @ViewBuilder
    private var mountedDrivesList: some View {
        if viewModel.availableMountedDrives.isEmpty {
            Spacer()
            Text("No mounted drives")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer()
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(viewModel.availableMountedDrives) { drive in
                        MountedDriveRow(
                            drive: drive,
                            canAddSource: viewModel.sourceDrives.count < TransferViewModel.maxSources,
                            canAddDestination: viewModel.destinationDrives.count < TransferViewModel.maxDestinations,
                            onAddSource: { viewModel.addSources([drive]) },
                            onAddDestination: { viewModel.addDestinations([drive]) },
                            onOpenInFinder: { drive in
                                FinderOpener().openInFinder(drive)
                            },
                            driveInfoWidth: mountedDriveInfoWidth
                        )
                        .accessibilityIdentifier("mountedDriveRow")
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var mountedDriveInfoWidth: CGFloat? {
        viewModel.availableMountedDrives
            .map(MountedDriveRow.driveInfoWidth(for:))
            .max()
    }

    private var transferRows: some View {
        let destinationCount = viewModel.destinationDrives.count
        return VStack(spacing: 0) {
            ForEach(Array(viewModel.sourceDrives.enumerated()), id: \.element.id) { sourceItem in
                ForEach(Array(viewModel.destinationDrives.enumerated()), id: \.element.id) { destinationItem in
                    let pairIndex = sourceItem.offset * destinationCount + destinationItem.offset
                    if pairIndex > 0 {
                        Divider()
                            .overlay(Color.white.opacity(0.2))
                    }

                    TransferRow(
                        source: sourceItem.element,
                        destination: destinationItem.element,
                        progress: viewModel.transferProgress[pairIndex]
                    )
                    .accessibilityIdentifier("transferRow")
                }
            }
        }
    }

    private var transferButtonTitle: String {
        guard let remaining = viewModel.estimatedTimeRemaining else {
            return "Transferring… · Estimating…"
        }
        return "Transferring… · \(TransferTimeEstimator.format(remaining))"
    }

    private var destinationsPanel: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    Text("Destination")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)

                    if viewModel.destinationDrives.isEmpty {
                        Spacer(minLength: 0)
                    }

                    ForEach(Array(viewModel.destinationDrives.enumerated()), id: \.element.id) { item in
                        DriveTile(
                            drive: item.element,
                            isTransferring: viewModel.isTransferring,
                            onRemove: { viewModel.removeDestination(at: item.offset) }
                        )
                        .accessibilityIdentifier("destinationTile")
                    }

                    if showsDestinationDropZone {
                        DriveDropZone(
                            title: "Drop destination or browse",
                            directoriesOnly: true,
                            onBrowse: browseDestinations
                        ) {
                            viewModel.addDestinations($0)
                        }
                        .accessibilityIdentifier("destinationDropZone")
                    }

                    if viewModel.destinationDrives.isEmpty {
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .padding(.top, 48)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 212)
        .frame(maxHeight: .infinity)
        .background(AppChromeColors.sidebar(reduceTransparency: reduceTransparency))
        .overlay(alignment: .top) {
            topEdgeFade
        }
        .contentShape(Rectangle())
        .onTapGesture {
            browseDestinations()
        }
        .fileImporter(
            isPresented: $showingDestinationImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                viewModel.addDestinations(
                    DriveDropHandler.drives(from: urls, directoriesOnly: true)
                )
            }
        }
        .accessibilityIdentifier("destinationPanel")
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            guard !viewModel.isTransferring else { return false }
            return DriveDropHandler.loadAll(providers, directoriesOnly: true) {
                viewModel.addDestinations($0)
            }
        }
    }
}
