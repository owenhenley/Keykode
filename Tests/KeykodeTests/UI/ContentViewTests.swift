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

        #expect(texts.contains("Add a source and at least one destination"))
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "startTransferButton").button().isDisabled())
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "sourceTile")
                .find(text: "Drop source or browse").string() == "Drop source or browse"
        )

        let dropZone = try inspection.find(viewWithAccessibilityIdentifier: "destinationDropZone")
        #expect(try dropZone.find(text: "Drop destinations or browse").string() == "Drop destinations or browse")
        #expect(try dropZone.find(text: "0 of 3").string() == "0 of 3")
    }

    @Test func oneDestinationShowsRowAndEnablesStart() throws {
        let context = makeContentContext(destinationCount: 1)
        defer { context.cleanUp() }
        let inspection = try contentView(context.viewModel).inspect()
        let texts = try textStrings(in: inspection)

        #expect(texts.contains("Source Card"))
        #expect(texts.contains("Destination 1"))
        #expect(matchingViews(id: "transferRow", in: inspection).count == 1)
        #expect(matchingViews(id: "destinationTile", in: inspection).count == 1)
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "startTransferButton").button().isDisabled() == false)
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "destinationDropZone").find(text: "1 of 3").string() == "1 of 3")
    }

    @Test func threeDestinationsHideDropZoneAndShowThreeTilesAndRows() throws {
        let context = makeContentContext(destinationCount: 3)
        defer { context.cleanUp() }
        let inspection = try contentView(context.viewModel).inspect()

        #expect(matchingViews(id: "destinationTile", in: inspection).count == 3)
        #expect(matchingViews(id: "transferRow", in: inspection).count == 3)
        #expect(!hasView(id: "destinationDropZone", in: inspection))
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
