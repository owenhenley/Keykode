import SwiftUI
import UniformTypeIdentifiers

struct DestinationDropZone: View {
    let count: Int
    let onAdd: @MainActor @Sendable ([DriveInfo]) -> Void

    @State private var showingFilePicker = false
    @State private var isDragging = false

    var body: some View {
        DropTilePlaceholder(
            title: "Drop destinations or browse",
            subtitle: "\(count) of \(TransferViewModel.maxDestinations)",
            isTargeted: isDragging
        )
        .onTapGesture {
            showingFilePicker = true
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDragging) { providers in
            handleDrop(providers)
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in
            handleFilePicker(result)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        DriveDropHandler.loadAll(providers, directoriesOnly: true, onComplete: onAdd)
    }

    private func handleFilePicker(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            let drives = DriveDropHandler.drives(from: urls, directoriesOnly: true)
            onAdd(drives)
        case .failure:
            break
        }
    }
}
