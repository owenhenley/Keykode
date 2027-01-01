import Foundation
import Testing
@testable import Keykode

@Suite(.integration)
@MainActor
struct QuitDuringTransferIntegrationTests {
    @Test func confirmingQuitCancelsActiveTransferCleansUpAndTerminates() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(
            Data(repeating: 0x5A, count: 4_096),
            at: sourceURL.appendingPathComponent("clip.mov")
        )
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let gate = QuitGate()
        let engine = CopyEngine(
            chunkSize: 1_024,
            afterCopyHook: { _, _ in
                gate.reached.signal()
                gate.resume.wait()
            }
        )
        let context = TransferViewModelTestContext(ignoredExtensions: [], copyEngine: engine)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        var confirmCalls = 0
        var terminateCalls = 0
        let delegate = makeQuitDelegate(
            confirm: { confirmCalls += 1; return true },
            terminate: { terminateCalls += 1 }
        )
        delegate.setViewModel(viewModel)

        let transfer = Task { await viewModel.runTransfer() }
        await waitForGate(gate)
        delegate.requestQuit()
        #expect(confirmCalls == 1)
        #expect(terminateCalls == 0)
        #expect(viewModel.isTransferring)

        gate.resume.signal()
        await transfer.value

        #expect(terminateCalls == 1)
        #expect(!viewModel.isTransferring)
        #expect(!viewModel.showError)
        #expect(partialFiles(in: destinationURL).isEmpty)
        let logURL = try #require(checksumLogs(in: destinationURL).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("Result:       FAILURE"))
        #expect(log.contains("Cancelled by user"))
    }

    @Test func cancellingQuitLetsActiveTransferFinish() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        let contents = Data(repeating: 0x7B, count: 4_096)
        try createFile(contents, at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let gate = QuitGate()
        let engine = CopyEngine(
            chunkSize: 1_024,
            afterCopyHook: { _, _ in
                gate.reached.signal()
                gate.resume.wait()
            }
        )
        let context = TransferViewModelTestContext(ignoredExtensions: [], copyEngine: engine)
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        var confirmCalls = 0
        var terminateCalls = 0
        let delegate = makeQuitDelegate(
            confirm: { confirmCalls += 1; return false },
            terminate: { terminateCalls += 1 }
        )
        delegate.setViewModel(viewModel)

        let transfer = Task { await viewModel.runTransfer() }
        await waitForGate(gate)
        delegate.requestQuit()
        #expect(confirmCalls == 1)
        gate.resume.signal()
        await transfer.value

        #expect(terminateCalls == 0)
        #expect(!viewModel.showError)
        #expect(viewModel.transferProgress[0]?.state == .completed)
        #expect(
            try Data(contentsOf: destinationURL.appendingPathComponent("Source/clip.mov")) == contents
        )
        #expect(partialFiles(in: destinationURL).isEmpty)
    }

    private func makeQuitDelegate(
        confirm: @escaping @MainActor () -> Bool,
        terminate: @escaping @MainActor () -> Void
    ) -> AppDelegate {
        AppDelegate(
            settings: AppSettings(store: InMemorySettingsStore()),
            statusItemFactory: QuitTestStatusItemFactory(),
            windowProvider: { nil },
            activateApplication: {},
            panelPresenter: QuitTestPanelPresenter(),
            autoSourceSelector: FakeAutoSourceSelector(),
            confirmQuitDuringTransfer: confirm,
            terminateApplication: terminate,
            replyToTermination: { _ in },
            dismissSheets: {}
        )
    }

    private func waitForGate(_ gate: QuitGate) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                gate.reached.wait()
                continuation.resume()
            }
        }
    }
}

private final class QuitGate: @unchecked Sendable {
    let reached = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
}

@MainActor
private final class QuitTestStatusItemFactory: MenuBarStatusItemFactory {
    func makeStatusItem() -> any MenuBarStatusItem { QuitTestStatusItem() }
    func removeStatusItem(_ item: any MenuBarStatusItem) {}
}

@MainActor
private final class QuitTestStatusItem: MenuBarStatusItem {
    var state: MenuBarIconState = .idle
    var progressPercent: Int?
    var toolTip: String?
    var onExpand: (() -> Void)?
    var onCollapse: (() -> Void)?
    var anchorFrame: CGRect?
    var anchorWindow: AnyObject?

    func endExpandedInterface() {}
}

@MainActor
private final class QuitTestPanelPresenter: MenuBarPanelPresenting {
    func show(anchor: CGRect?, excludingWindow: AnyObject?) {}
    func hide() {}
}
