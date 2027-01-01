enum CollapsedFolderLocation: String, CaseIterable, Sendable {
    case sourceFolder
    case destinationFolder

    var title: String {
        switch self {
        case .sourceFolder:
            return "In source folder"
        case .destinationFolder:
            return "Directly in destination folder"
        }
    }

    var detail: String {
        switch self {
        case .sourceFolder:
            return "Copy only video files, flat into a folder named after the source."
        case .destinationFolder:
            return "Copy only video files, flat directly into the destination folder."
        }
    }

    var folderLayoutMode: FolderLayoutMode {
        switch self {
        case .sourceFolder:
            return .collapsedToSourceFolder
        case .destinationFolder:
            return .collapsedToDestination
        }
    }
}
