import SwiftUI
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct ContentViewTests {
    @Test func emptyStateShowsPlaceholdersAndDisablesStart() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let inspection = try contentView(context.viewModel).inspect()
        let texts = try textStrings(in: inspection)

        #expect(texts.contains("Mounted Drives"))
        #expect(texts.contains("No mounted drives"))
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "startTransferButton").button().isDisabled())
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "sourceTile")
                .find(text: "Drop source or browse").string() == "Drop source or browse"
        )

        let dropZone = try inspection.find(viewWithAccessibilityIdentifier: "destinationDropZone")
        #expect(try dropZone.find(text: "Drop destination or browse").string() == "Drop destination or browse")
    }

    @Test func oneDestinationShowsRowAndEnablesStart() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let inspection = try contentView(context.viewModel).inspect()
        let texts = try textStrings(in: inspection)

        #expect(texts.contains("Source Card"))
        #expect(texts.contains("Destination 1"))
        #expect(matchingViews(id: "destinationTile", in: inspection).count == 1)
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "startTransferButton").button().isDisabled() == false)
        #expect(hasView(id: "destinationDropZone", in: inspection))
        #expect(hasView(id: "sourceDropZone", in: inspection))

        context.viewModel.isTransferring = true
        let transferringInspection = try contentView(context.viewModel).inspect()
        #expect(matchingViews(id: "transferRow", in: transferringInspection).count == 1)
    }

    @Test func fifthSourceAndDestinationHideDropZonesAndRemovingRestoresThem() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel

        viewModel.addSources((2...5).map { index in
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/source-\(index)"), name: "Source \(index)")
        })
        viewModel.addDestinations((2...5).map { index in
            makeDriveInfo(
                at: URL(fileURLWithPath: "/Volumes/destination-\(index)"),
                name: "Destination \(index)"
            )
        })

        let fullInspection = try contentView(viewModel).inspect()
        #expect(viewModel.sourceDrives.count == 5)
        #expect(viewModel.destinationDrives.count == 5)
        #expect(!hasView(id: "sourceDropZone", in: fullInspection))
        #expect(!hasView(id: "destinationDropZone", in: fullInspection))

        viewModel.removeSource(at: 4)
        let afterSourceRemoval = try contentView(viewModel).inspect()
        #expect(hasView(id: "sourceDropZone", in: afterSourceRemoval))
        #expect(!hasView(id: "destinationDropZone", in: afterSourceRemoval))

        viewModel.removeDestination(at: 4)
        let afterDestinationRemoval = try contentView(viewModel).inspect()
        #expect(hasView(id: "destinationDropZone", in: afterDestinationRemoval))
    }

    @Test func fiveDestinationsHideDropZoneAndShowFiveTiles() throws {
        let context = makeContentContext(destinationCount: 5)
        defer { context.cleanUp() }
        let inspection = try contentView(context.viewModel).inspect()

        #expect(matchingViews(id: "destinationTile", in: inspection).count == 5)
        #expect(!hasView(id: "destinationDropZone", in: inspection))
        #expect(matchingViews(id: "transferRow", in: inspection).isEmpty)

        context.viewModel.isTransferring = true
        let transferringInspection = try contentView(context.viewModel).inspect()
        #expect(matchingViews(id: "transferRow", in: transferringInspection).count == 5)
    }

    @Test func multipleSourcesShowTransferRowsForEverySourceDestinationPairWhileTransferring() throws {
        let context = makeContentContext(destinationCount: 2)
        defer { context.cleanUp() }
        let secondSource = makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/source-two"),
            name: "Source Two"
        )
        context.viewModel.addSources([secondSource])
        let idleInspection = try contentView(context.viewModel).inspect()

        #expect(matchingViews(id: "sourceTile", in: idleInspection).count == 2)
        #expect(hasView(id: "sourceDropZone", in: idleInspection))
        #expect(matchingViews(id: "transferRow", in: idleInspection).isEmpty)

        context.viewModel.isTransferring = true
        let transferringInspection = try contentView(context.viewModel).inspect()
        #expect(matchingViews(id: "transferRow", in: transferringInspection).count == 4)
        #expect(!hasView(id: "sourceDropZone", in: transferringInspection))
    }

    @Test func mountedDrivesHideSelectedAndReturnWhenRemoved() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let available = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Available"), name: "Available")
        viewModel.mountedDrives = [
            available,
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/source-card"), name: "Source Card"),
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/destination-1"), name: "Destination 1")
        ]

        let inspection = try contentView(viewModel).inspect()
        #expect(matchingViews(id: "mountedDriveRow", in: inspection).count == 1)
        #expect(try textStrings(in: inspection).contains("Available"))

        try inspection.find(viewWithAccessibilityIdentifier: "mountedDriveAddDestinationButton")
            .button().tap()
        #expect(viewModel.destinationDrives.map(\.name) == ["Destination 1", "Available"])
        let afterAdd = try contentView(viewModel).inspect()
        #expect(matchingViews(id: "mountedDriveRow", in: afterAdd).isEmpty)

        viewModel.removeDestination(at: 1)
        let afterRemove = try contentView(viewModel).inspect()
        #expect(matchingViews(id: "mountedDriveRow", in: afterRemove).count == 1)
    }

    @Test func transferringHidesRemoveButtonsAndDropZoneAndDisablesStart() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        context.viewModel.isTransferring = true
        let inspection = try contentView(context.viewModel).inspect()
        let startButton = try inspection.find(viewWithAccessibilityIdentifier: "startTransferButton")

        #expect(try startButton.button().isDisabled())
        #expect(try startButton.find(text: "Transferring… · Estimating…").string() == "Transferring… · Estimating…")
        #expect(hasView(id: "cancelTransferButton", in: inspection))
        #expect(matchingViews(id: "removeDriveButton", in: inspection).isEmpty)
        #expect(!hasView(id: "destinationDropZone", in: inspection))
    }

    @Test func cancelButtonOnlyAppearsWhileTransferringAndRequestsConfirmation() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let view = contentView(viewModel)

        #expect(!hasView(id: "cancelTransferButton", in: try view.inspect()))

        viewModel.isTransferring = true
        let inspection = try view.inspect()
        try inspection.find(viewWithAccessibilityIdentifier: "cancelTransferButton").button().tap()

        #expect(viewModel.showingCancelConfirmation)
    }

    @Test func transferringButtonShowsItsFormattedEstimate() throws {
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            initialEstimatedTimeRemaining: 180
        )
        defer { context.cleanUp() }
        context.viewModel.isTransferring = true

        let button = try contentView(context.viewModel).inspect()
            .find(viewWithAccessibilityIdentifier: "startTransferButton")

        #expect(
            try button.find(text: "Transferring… · About 3 min left").string()
                == "Transferring… · About 3 min left"
        )
    }

    @Test func removingDestinationTileRemovesTheMatchingDestination() throws {
        let context = makeContentContext(destinationCount: 3)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let inspection = try contentView(viewModel).inspect()
        let destinationTiles = matchingViews(id: "destinationTile", in: inspection)
        let secondTile = try #require(
            destinationTiles.first { (try? $0.find(text: "Destination 2")) != nil }
        )

        try secondTile.find(viewWithAccessibilityIdentifier: "removeDriveButton").button().tap()

        #expect(viewModel.destinationDrives.map(\.name) == ["Destination 1", "Destination 3"])
    }

    @Test func removingSourceTileClearsTheSource() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let inspection = try contentView(viewModel).inspect()

        try inspection.find(viewWithAccessibilityIdentifier: "sourceTile")
            .find(viewWithAccessibilityIdentifier: "removeDriveButton")
            .button()
            .tap()

        #expect(viewModel.sourceDrive == nil)
    }

    @Test func transferRowShowsEachStatusAndFileCount() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.isTransferring = true
        let states: [(TransferState, String)] = [
            (.transferring, "Transferring"),
            (.verifying, "Verifying"),
            (.completed, "Completed"),
            (.failed, "Failed"),
            (.cancelled, "Cancelled")
        ]

        for (state, expectedStatus) in states {
            viewModel.transferProgress[0] = makeTransferProgress(
                totalFiles: 5,
                currentFileIndex: 2,
                totalBytes: 100,
                state: state
            )
            let inspection = try contentView(viewModel).inspect()
            let texts = try textStrings(in: inspection)
            #expect(texts.contains(expectedStatus))
            #expect(texts.contains("3 of 5 files"))
        }

        viewModel.transferProgress.removeValue(forKey: 0)
        #expect(try textStrings(in: contentView(viewModel).inspect()).contains("Ready"))
    }

    @Test func errorModalAppearsWithMessageAndDismissesFromOK() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let view = contentView(viewModel)
        #expect(!(try textStrings(in: view.inspect())).contains("Transfer Error"))

        viewModel.errorMessage = "The source could not be read."
        viewModel.showError = true
        let inspection = try view.inspect()
        let texts = try textStrings(in: inspection)
        #expect(texts.contains("Transfer Error"))
        #expect(texts.contains("The source could not be read."))

        try inspection.find(viewWithAccessibilityIdentifier: "errorOKButton").button().tap()

        #expect(!viewModel.showError)
    }

    @Test func multiSourceDirectFallbackNoticeShowsOnlyWhenNeeded() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let secondSource = makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/source-two"),
            name: "Source Two"
        )

        #expect(!hasView(id: "multiSourceDirectFallbackNotice", in: try contentView(viewModel).inspect()))

        viewModel.settings.collapseFolderStructure = true
        viewModel.settings.collapsedFolderLocation = .destinationFolder
        viewModel.addSources([secondSource])

        let inspection = try contentView(viewModel).inspect()
        #expect(hasView(id: "multiSourceDirectFallbackNotice", in: inspection))
        #expect(try textStrings(in: inspection).contains(
            "Direct to destination is unavailable for multiple sources, so each source will go into its own folder."
        ))

        viewModel.removeSource(at: 1)
        #expect(!hasView(id: "multiSourceDirectFallbackNotice", in: try contentView(viewModel).inspect()))
    }

    @Test func gearButtonOpensSettingsState() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel

        try contentView(viewModel).inspect()
            .find(viewWithAccessibilityIdentifier: "settingsButton")
            .button()
            .tap()

        #expect(viewModel.showingSettings)
    }
}

@MainActor
private func contentView(_ viewModel: TransferViewModel) -> some View {
    ContentView()
        .environmentObject(viewModel)
}

@MainActor
private func makeContentContext(destinationCount: Int) -> TransferViewModelTestContext {
    let context = TransferViewModelTestContext(ignoredExtensions: [])
    context.viewModel.sourceDrive = makeDriveInfo(
        at: URL(fileURLWithPath: "/Volumes/source-card"),
        name: "Source Card"
    )
    context.viewModel.addDestinations((1...destinationCount).map { index in
        makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/destination-\(index)"),
            name: "Destination \(index)"
        )
    })
    return context
}

@MainActor
private func textStrings(in inspection: InspectableView<ViewType.ClassifiedView>) throws -> [String] {
    try inspection.findAll(ViewType.Text.self).map { try $0.string() }
}

@MainActor
private func matchingViews(
    id: String,
    in inspection: InspectableView<ViewType.ClassifiedView>
) -> [InspectableView<ViewType.ClassifiedView>] {
    inspection.findAll { (try? $0.accessibilityIdentifier()) == id }
}

@MainActor
private func hasView(id: String, in inspection: InspectableView<ViewType.ClassifiedView>) -> Bool {
    do {
        _ = try inspection.find(viewWithAccessibilityIdentifier: id)
        return true
    } catch {
        return false
    }
}
