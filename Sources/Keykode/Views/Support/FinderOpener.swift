import AppKit

/// Opens a folder in Finder, or reveals a file in its containing folder.
@MainActor
struct FinderOpener {
    var openFolder: @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
    var revealFile: @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }

    func openInFinder(_ drive: DriveInfo) {
        if drive.isDirectory {
            openFolder(drive.url)
        } else {
            revealFile(drive.url)
        }
    }
}
