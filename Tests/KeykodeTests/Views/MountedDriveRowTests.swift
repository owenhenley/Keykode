import Foundation
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct MountedDriveRowTests {
    @Test func doubleClickOpensTheDriveInFinder() throws {
        let url = URL(fileURLWithPath: "/Volumes/Card")
        let drive = makeDriveInfo(at: url, name: "Card")
        var openedDrive: DriveInfo?
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { openedDrive = $0 }
        )

        let target = try row.inspect()
            .find(viewWithAccessibilityIdentifier: "mountedDriveOpenInFinderTarget")
        try target.callOnTapGesture()

        #expect(openedDrive?.url == url)
    }

    @Test func openInFinderButtonOpensTheDriveInFinder() throws {
        let url = URL(fileURLWithPath: "/Volumes/Card")
        let drive = makeDriveInfo(at: url, name: "Card")
        var openedDrive: DriveInfo?
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { openedDrive = $0 }
        )

        try row.inspect()
            .find(viewWithAccessibilityIdentifier: "mountedDriveOpenInFinderButton")
            .button()
            .tap()

        #expect(openedDrive?.url == url)
    }

    @Test func openInFinderButtonRemainsEnabledWhenNoMoreSourcesCanBeAdded() throws {
        let drive = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Card"), name: "Card")
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: false,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { _ in }
        )

        let button = try row.inspect()
            .find(viewWithAccessibilityIdentifier: "mountedDriveOpenInFinderButton")
            .button()

        #expect(!button.isDisabled())
    }

    @Test func sourceAndDestinationButtonsInvokeCallbacksAndRespectAvailability() throws {
        let drive = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Card"), name: "Card")
        var sourceAdds = 0
        var destinationAdds = 0
        let enabledRow = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: { sourceAdds += 1 },
            onAddDestination: { destinationAdds += 1 },
            onOpenInFinder: { _ in }
        )

        let enabledInspection = try enabledRow.inspect()
        try enabledInspection.find(viewWithAccessibilityIdentifier: "mountedDriveAddSourceButton")
            .button()
            .tap()
        try enabledInspection.find(viewWithAccessibilityIdentifier: "mountedDriveAddDestinationButton")
            .button()
            .tap()
        #expect(sourceAdds == 1)
        #expect(destinationAdds == 1)

        let disabledRow = MountedDriveRow(
            drive: drive,
            canAddSource: false,
            canAddDestination: false,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { _ in }
        )
        let disabledInspection = try disabledRow.inspect()
        #expect(
            try disabledInspection.find(viewWithAccessibilityIdentifier: "mountedDriveAddSourceButton")
                .button()
                .isDisabled()
        )
        #expect(
            try disabledInspection.find(viewWithAccessibilityIdentifier: "mountedDriveAddDestinationButton")
                .button()
                .isDisabled()
        )
    }

    @Test func driveInfoWidthGrowsWithLongerNames() {
        let short = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/A"), name: "Card")
        let long = makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/B"),
            name: "A Very Long External Drive Name"
        )

        #expect(MountedDriveRow.driveInfoWidth(for: long) > MountedDriveRow.driveInfoWidth(for: short))
    }

    @Test func openDriveInFinderUsesTheInjectedHandler() {
        let url = URL(fileURLWithPath: "/Volumes/Card")
        let drive = makeDriveInfo(at: url, name: "Card")
        var openedDrive: DriveInfo?
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { openedDrive = $0 }
        )

        row.openDriveInFinder()

        #expect(openedDrive?.url == url)
    }

    @Test func contextMenuEjectsVolumeDrives() {
        let url = URL(fileURLWithPath: "/Volumes/Card")
        let drive = DriveInfo(
            name: "Card",
            path: url.path,
            size: 0,
            url: url,
            isDirectory: true,
            isVolume: true
        )
        var ejectedURL: URL?
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { _ in },
            eject: { ejectedURL = $0 }
        )

        #expect(row.contextMenuIncludesEject)

        row.ejectDrive()

        #expect(ejectedURL == url)
    }

    @Test func contextMenuDoesNotEjectNonVolumeRows() {
        let url = URL(fileURLWithPath: "/Volumes/Folder")
        let drive = makeDriveInfo(at: url, name: "Folder", isDirectory: true)
        let row = MountedDriveRow(
            drive: drive,
            canAddSource: true,
            canAddDestination: true,
            onAddSource: {},
            onAddDestination: {},
            onOpenInFinder: { _ in }
        )

        #expect(!row.contextMenuIncludesEject)
    }
}
