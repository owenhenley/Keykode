import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct DriveTileTests {
    @Test func revealAndRemoveActionsUseInjectedHandlers() {
        let url = URL(fileURLWithPath: "/Volumes/Source")
        let drive = makeDriveInfo(at: url, name: "Source")
        var revealedURL: URL?
        var removeCount = 0
        let tile = DriveTile(
            drive: drive,
            isTransferring: false,
            onRemove: { removeCount += 1 },
            reveal: { revealedURL = $0 }
        )

        tile.revealDriveInFinder()
        tile.removeDrive()

        #expect(revealedURL == url)
        #expect(removeCount == 1)
        #expect(tile.contextMenuIncludesRemove)
    }

    @Test func contextMenuRemoveIsUnavailableWhileTransferring() {
        let tile = DriveTile(
            drive: makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Source")),
            isTransferring: true,
            onRemove: {}
        )

        #expect(!tile.contextMenuIncludesRemove)
    }
}
