import SwiftUI
import UniformTypeIdentifiers

struct DriveSelector: View {
    @Binding var drive: DriveInfo?
    let onClear: (() -> Void)?
    var isTransferring = false

    @State private var showingFilePicker = false
    @State private var isDragging = false

    var body: some View {
        Group {
            if let drive {
                DriveTile(
                    drive: drive,
                    isTransferring: isTransferring,
                    isTargeted: isDragging,
                    onRemove: {
                        self.drive = nil
                        onClear?()
                    }
                )
            } else {
                DropTilePlaceholder(
                    title: "Drop source or browse",
                    isTargeted: isDragging
                )
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            showingFilePicker = true
        }
        .onDrop(of: [.fileURL], isTargeted: $isDragging) { providers in
            handleDrop(providers)
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.folder, .movie, .video],
            allowsMultipleSelection: false
        ) { result in
            handleFilePicker(result)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        DriveDropHandler.loadFirst(
            providers,
            directoriesOnly: false
        ) { drives in
            if let drive = drives.first {
                self.drive = drive
            }
        }
    }

    private func handleFilePicker(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let drive = DriveDropHandler.drives(from: urls, directoriesOnly: false).first {
                self.drive = drive
            }
        case .failure:
            break
        }
    }
}
