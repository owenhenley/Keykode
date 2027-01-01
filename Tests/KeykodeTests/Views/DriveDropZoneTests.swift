import Foundation
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct DriveDropZoneTests {
    @Test func tappingDropZoneRequestsBrowse() throws {
        var browseCount = 0
        let view = DriveDropZone(
            title: "Drop source or browse",
            directoriesOnly: false,
            onBrowse: { browseCount += 1 },
            onAdd: { _ in }
        )

        try view.inspect().find(ViewType.View<DropTilePlaceholder>.self).callOnTapGesture()

        #expect(browseCount == 1)
    }
}
