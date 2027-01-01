import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct FinderOpenerTests {
    @Test func folderOpensAtTheFolderInFinder() {
        let url = URL(fileURLWithPath: "/Volumes/Card", isDirectory: true)
        let drive = makeDriveInfo(at: url, isDirectory: true)
        var openedFolders: [URL] = []
        var revealedFiles: [URL] = []
        let opener = FinderOpener(
            openFolder: { openedFolders.append($0) },
            revealFile: { revealedFiles.append($0) }
        )

        opener.openInFinder(drive)

        #expect(openedFolders == [url])
        #expect(revealedFiles.isEmpty)
    }

    @Test func fileIsRevealedInFinderInsteadOfOpened() {
        let url = URL(fileURLWithPath: "/Volumes/Card/clip.mov", isDirectory: false)
        let drive = makeDriveInfo(at: url, isDirectory: false)
        var openedFolders: [URL] = []
        var revealedFiles: [URL] = []
        let opener = FinderOpener(
            openFolder: { openedFolders.append($0) },
            revealFile: { revealedFiles.append($0) }
        )

        opener.openInFinder(drive)

        #expect(openedFolders.isEmpty)
        #expect(revealedFiles == [url])
    }
}
