import AppKit
import SwiftUI
import Testing
import SnapshotTesting
@testable import Keykode

@Suite
@MainActor
struct SnapshotTests {
    @Test func emptyContent() {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let view = ContentView().environmentObject(context.viewModel)

        assertSnapshot(
            of: hostingView(view, size: CGSize(width: 900, height: 628)),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "empty-content"
        )
    }

    @Test func readyContentWithTwoDestinations() {
        let context = makeSnapshotContext(destinationCount: 2)
        defer { context.cleanUp() }
        let view = ContentView().environmentObject(context.viewModel)

        assertSnapshot(
            of: hostingView(view, size: CGSize(width: 900, height: 628)),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "ready-two-destinations"
        )
    }

    @Test func transferringContentWithMixedProgress() {
        let context = makeSnapshotContext(destinationCount: 2)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.isTransferring = true
        viewModel.transferProgress[0] = makeTransferProgress(
            totalFiles: 4,
            currentFileIndex: 1,
            transferBytes: 60,
            totalBytes: 100,
            verificationBytes: 30,
            state: .verifying
        )
        viewModel.transferProgress[1] = makeTransferProgress(
            totalFiles: 4,
            currentFileIndex: 3,
            transferBytes: 100,
            totalBytes: 100,
            verificationBytes: 100,
            state: .completed
        )
        let view = ContentView().environmentObject(viewModel)

        assertSnapshot(
            of: hostingView(view, size: CGSize(width: 900, height: 628)),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "transferring-mixed-progress"
        )
    }

    @Test func failedContentWithErrorModal() {
        let context = makeSnapshotContext(destinationCount: 1)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.transferProgress[0] = makeTransferProgress(
            totalFiles: 4,
            currentFileIndex: 1,
            transferBytes: 60,
            totalBytes: 100,
            verificationBytes: 30,
            state: .failed
        )
        viewModel.errorMessage = "Could not finish writing the clip."
        viewModel.showError = true
        let view = ContentView().environmentObject(viewModel)

        assertSnapshot(
            of: hostingView(view, size: CGSize(width: 900, height: 628)),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "failed-with-error"
        )
    }

    @Test func contentWithThreeDestinations() {
        let context = makeSnapshotContext(destinationCount: 3)
        defer { context.cleanUp() }
        let view = ContentView().environmentObject(context.viewModel)

        assertSnapshot(
            of: hostingView(view, size: CGSize(width: 900, height: 628)),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "three-destinations"
        )
    }

    @Test func settingsWithDefaultExtensions() {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }

        assertSnapshot(
            of: hostingView(
                SettingsView(settings: context.settings, appVersion: "0.0.0-test"),
                size: CGSize(width: 500, height: 600)
            ),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "settings-default-extensions"
        )
    }

    @Test func settingsFullList() {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }

        assertSnapshot(
            of: hostingView(
                SettingsView(settings: context.settings, appVersion: "0.0.0-test"),
                size: CGSize(width: 500, height: 1000)
            ),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "settings-full-list"
        )
    }

    @Test func menuBarPanelIdle() {
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let view = MenuBarPanelView(
            viewModel: context.viewModel,
            onOpen: {},
            onSettings: {},
            onQuit: {},
            appVersion: "0.0.0-test"
        )

        assertSnapshot(
            of: fittingHostingView(view),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "menu-bar-panel-idle"
        )
    }

    @Test func menuBarPanelTransferring() {
        let context = makeSnapshotContext(destinationCount: 2)
        defer { context.cleanUp() }
        context.viewModel.isTransferring = true
        context.viewModel.transferProgress = [
            0: makeTransferProgress(
                totalFiles: 3,
                currentFileIndex: 1,
                transferBytes: 70,
                totalBytes: 100,
                verificationBytes: 42,
                state: .verifying
            ),
            1: makeTransferProgress(
                totalFiles: 3,
                currentFileIndex: 2,
                transferBytes: 100,
                totalBytes: 100,
                verificationBytes: 80,
                state: .verifying
            ),
        ]
        let view = MenuBarPanelView(
            viewModel: context.viewModel,
            onOpen: {},
            onSettings: {},
            onQuit: {},
            appVersion: "0.0.0-test"
        )

        assertSnapshot(
            of: fittingHostingView(view),
            as: .image(precision: 0.98, perceptualPrecision: 0.98),
            named: "menu-bar-panel-transferring"
        )
    }
}

@MainActor
private func makeSnapshotContext(destinationCount: Int) -> TransferViewModelTestContext {
    let context = TransferViewModelTestContext(
        ignoredExtensions: [],
        initialEstimatedTimeRemaining: 180
    )
    context.viewModel.sourceDrive = makeDriveInfo(
        at: URL(fileURLWithPath: "/Volumes/Source-Card"),
        name: "Source Card"
    )
    context.viewModel.addDestinations((1...destinationCount).map { index in
        makeDriveInfo(
            at: URL(fileURLWithPath: "/Volumes/Copy-\(index)"),
            name: "Copy \(index)"
        )
    })
    return context
}

@MainActor
private func hostingView<Content: View>(_ content: Content, size: CGSize) -> NSView {
    let view = NSHostingView(rootView: content.frame(width: size.width, height: size.height))
    view.frame = NSRect(origin: .zero, size: size)
    view.appearance = NSAppearance(named: .darkAqua)
    view.layoutSubtreeIfNeeded()
    retainScaledSnapshotWindow(for: view)
    return view
}

@MainActor
private func fittingHostingView<Content: View>(_ content: Content) -> NSView {
    let view = NSHostingView(rootView: content)
    view.appearance = NSAppearance(named: .darkAqua)
    view.layoutSubtreeIfNeeded()
    view.frame = NSRect(origin: .zero, size: view.fittingSize)
    view.layoutSubtreeIfNeeded()
    retainScaledSnapshotWindow(for: view)
    return view
}

@MainActor
private func retainScaledSnapshotWindow(for view: NSView) {
    let window = ScaledSnapshotWindow()
    window.appearance = NSAppearance(named: .darkAqua)
    window.colorSpace = NSColorSpace.genericRGB
    window.contentView = NSView()
    window.contentView?.addSubview(view)
    SnapshotWindowCache.windows.append(window)
}

@MainActor
private final class ScaledSnapshotWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}

@MainActor
private enum SnapshotWindowCache {
    static var windows: [ScaledSnapshotWindow] = []
}
