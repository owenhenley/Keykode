import SwiftUI

struct ContentView: View {
    @EnvironmentObject var viewModel: TransferViewModel

    var body: some View {
        HStack(spacing: 0) {
            sourcePanel
            transferPanel
            destinationsPanel
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            SettingsView()
                .frame(width: 500, height: 600)
        }
    }

    private var sourcePanel: some View {
        VStack(spacing: 16) {
            Text("Source")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity)

            DriveSelector(
                drive: $viewModel.sourceDrive,
                onClear: { viewModel.clearSource() },
                isTransferring: viewModel.isTransferring
            )
            .accessibilityIdentifier("sourceTile")
        }
        .padding(16)
        .frame(width: 200)
        .frame(maxHeight: .infinity)
        .background(Color(white: 0.08))
    }

    private var transferPanel: some View {
        VStack(spacing: 0) {
            Text("Transfers")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
                .padding(.bottom, 12)

            if viewModel.sourceDrive == nil || viewModel.destinationDrives.isEmpty {
                Spacer()
                Text("Add a source and at least one destination")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.4))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(viewModel.destinationDrives.enumerated()), id: \.element.id) { item in
                            if item.offset > 0 {
                                Divider()
                                    .overlay(Color.white.opacity(0.2))
                            }

                            TransferRow(
                                sourceName: viewModel.sourceDrive?.name ?? "",
                                destination: item.element,
                                progress: viewModel.transferProgress[item.offset]
                            )
                            .accessibilityIdentifier("transferRow")
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }

            Button(action: {
                viewModel.startTransfer()
            }) {
                HStack {
                    if viewModel.isTransferring {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: Color(white: 0.11)))
                            .scaleEffect(0.8)
                        Text("Transferring...")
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
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.12))
    }

    private var destinationsPanel: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    Text("Destinations")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)

                    ForEach(Array(viewModel.destinationDrives.enumerated()), id: \.element.id) { item in
                        DriveTile(
                            drive: item.element,
                            isTransferring: viewModel.isTransferring,
                            onRemove: { viewModel.removeDestination(at: item.offset) }
                        )
                        .accessibilityIdentifier("destinationTile")
                    }

                    if viewModel.destinationDrives.count < TransferViewModel.maxDestinations &&
                        !viewModel.isTransferring {
                        DestinationDropZone(count: viewModel.destinationDrives.count) {
                            viewModel.addDestinations($0)
                        }
                        .accessibilityIdentifier("destinationDropZone")
                    }
                }
                .padding(16)
                .frame(minHeight: geometry.size.height)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 200)
        .frame(maxHeight: .infinity)
        .background(Color(white: 0.08))
    }
}
