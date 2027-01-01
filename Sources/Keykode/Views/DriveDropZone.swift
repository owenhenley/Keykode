import SwiftUI
import UniformTypeIdentifiers

struct DriveDropZone: View {
    let title: String
    let directoriesOnly: Bool
    let onBrowse: () -> Void
    let onAdd: @MainActor @Sendable ([DriveInfo]) -> Void

    @State private var isDragging = false

    var body: some View {
        DropTilePlaceholder(title: title, isTargeted: isDragging)
            .onTapGesture {
                onBrowse()
            }
            .onDrop(of: [UTType.fileURL], isTargeted: $isDragging) { providers in
                DriveDropHandler.loadAll(
                    providers,
                    directoriesOnly: directoriesOnly,
                    onComplete: onAdd
                )
            }
    }
}
