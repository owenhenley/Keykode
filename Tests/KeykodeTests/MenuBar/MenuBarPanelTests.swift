import Foundation
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct MenuBarPanelTests {
    @Test func panelOriginCentersUnderAnchor() {
        let origin = MenuBarPanel.panelOrigin(
            anchor: CGRect(x: 400, y: 700, width: 20, height: 20),
            panelSize: CGSize(width: 320, height: 200),
            screenFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800)
        )

        #expect(origin == CGPoint(x: 250, y: 496))
    }

    @Test func panelOriginClampsAtRightEdge() {
        let origin = MenuBarPanel.panelOrigin(
            anchor: CGRect(x: 950, y: 700, width: 20, height: 20),
            panelSize: CGSize(width: 320, height: 200),
            screenFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800)
        )

        #expect(origin == CGPoint(x: 680, y: 496))
    }

    @Test func panelOriginClampsAtLeftEdge() {
        let origin = MenuBarPanel.panelOrigin(
            anchor: CGRect(x: -10, y: 700, width: 20, height: 20),
            panelSize: CGSize(width: 320, height: 200),
            screenFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800)
        )

        #expect(origin == CGPoint(x: 0, y: 496))
    }

    @Test func idlePanelShowsNoTransferText() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let view = makePanelView(context.viewModel)

        let idleText = try view.inspect()
            .find(viewWithAccessibilityIdentifier: "menuBarPanelIdleText")
            .text()
            .string()
        #expect(idleText == "No transfer running")
    }

    @Test func panelShowsDestinationNamesAndPercentages() throws {
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            initialEstimatedTimeRemaining: 180
        )
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/Source"),
            name: "Source"
        )
        context.viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Copy-One"), name: "Copy One"),
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Copy-Two"), name: "Copy Two"),
        ])
        context.viewModel.transferProgress = [
            0: makeTransferProgress(
                transferBytes: 70,
                totalBytes: 100,
                verificationBytes: 42,
                state: .verifying
            ),
            1: makeTransferProgress(
                transferBytes: 100,
                totalBytes: 100,
                verificationBytes: 80,
                state: .verifying
            ),
        ]
        let inspection = try makePanelView(context.viewModel).inspect()

        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationName.0").text().string()
                == "Copy One"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationName.1").text().string()
                == "Copy Two"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationPercent.0").text().string()
                == "42%"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationState.0").text().string()
                == "Verifying"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationPercent.1").text().string()
                == "80%"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelOverallPercent").text().string()
                == "61% · About 3 min left"
        )
    }

    @Test func panelShowsEverySourceDestinationPair() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        context.viewModel.addSources([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Source-A"), name: "Source A"),
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Source-B"), name: "Source B")
        ])
        context.viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Copy-One"), name: "Copy One")
        ])
        context.viewModel.transferProgress = [
            0: makeTransferProgress(totalBytes: 100, verificationBytes: 100, state: .completed),
            1: makeTransferProgress(totalBytes: 100, verificationBytes: 40, state: .verifying),
        ]
        let inspection = try makePanelView(context.viewModel).inspect()

        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationName.0").text().string()
                == "Source A → Copy One"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationName.1").text().string()
                == "Source B → Copy One"
        )
    }

    @Test func panelShowsCancelledDestinationState() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/Source"),
            name: "Source"
        )
        context.viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Copy-One"), name: "Copy One")
        ])
        context.viewModel.transferProgress[0] = makeTransferProgress(state: .cancelled)

        let state = try makePanelView(context.viewModel).inspect()
            .find(viewWithAccessibilityIdentifier: "menuBarPanelDestinationState.0")
            .text()
            .string()

        #expect(state == "Cancelled")
    }

    @Test func eachPanelButtonInvokesItsActionAndDismisses() throws {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        var openCount = 0
        var settingsCount = 0
        var quitCount = 0
        var dismissCount = 0
        let view = MenuBarPanelView(
            viewModel: context.viewModel,
            onOpen: { openCount += 1 },
            onSettings: { settingsCount += 1 },
            onQuit: { quitCount += 1 },
            onDismiss: { dismissCount += 1 }
        )
        let inspection = try view.inspect()

        try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelOpenButton").button().tap()
        try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelSettingsButton").button().tap()
        try inspection.find(viewWithAccessibilityIdentifier: "menuBarPanelQuitButton").button().tap()

        #expect(openCount == 1)
        #expect(settingsCount == 1)
        #expect(quitCount == 1)
        #expect(dismissCount == 3)
    }

    private func makePanelView(_ viewModel: TransferViewModel) -> MenuBarPanelView {
        MenuBarPanelView(
            viewModel: viewModel,
            onOpen: {},
            onSettings: {},
            onQuit: {}
        )
    }
}
