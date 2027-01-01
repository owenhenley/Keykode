enum FolderLayoutMode: String, Sendable {
    case original
    case collapsedToSourceFolder
    case collapsedToDestination

    var isCollapsed: Bool {
        self != .original
    }

    var usesSourceFolder: Bool {
        self != .collapsedToDestination
    }

    var logDescription: String {
        switch self {
        case .original:
            return "Original folder structure"
        case .collapsedToSourceFolder:
            return "Collapsed into source folder"
        case .collapsedToDestination:
            return "Collapsed into destination folder"
        }
    }
}
