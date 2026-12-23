import Foundation
import Dispatch
import Testing
@testable import Keykode

@Suite
@MainActor
struct TransferViewModelTests {
    @Test func cancellingTransferDoesNotShowAnErrorAndClearsTheEstimate() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(
            Data(repeating: 0x29, count: 4_096),
            at: sourceURL.appendingPathComponent("clip.mov")
        )
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let gate = TransferHookGate()
        let engine = CopyEngine(
            chunkSize: 1_024,
            afterCopyHook: { _, _ in
                gate.reached.signal()
                gate.resume.wait()
            }
        )
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            initialEstimatedTimeRemaining: 123,
            copyEngine: engine
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        let transfer = Task { await viewModel.runTransfer() }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                gate.reached.wait()
                continuation.resume()
            }
        }
        viewModel.cancelTransfer()
        gate.resume.signal()
        await transfer.value

        #expect(!viewModel.showError)
        #expect(!viewModel.isTransferring)
        #expect(viewModel.transferProgress[0]?.state == .cancelled)
        #expect(viewModel.estimatedTimeRemaining == nil)
        #expect(!viewModel.showingCancelConfirmation)
    }

    @Test func addDestinationsCapsAtThreeAndPreservesOrder() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let drives = (1...4).map { index in
            makeDriveInfo(at: URL(fileURLWithPath: "/drive\(index)"), name: "Drive \(index)")
        }

        viewModel.addDestinations(drives)

        #expect(viewModel.destinationDrives.count == TransferViewModel.maxDestinations)
        #expect(viewModel.destinationDrives.map(\.name) == ["Drive 1", "Drive 2", "Drive 3"])
    }

    @Test func addDestinationsSkipsDuplicatePaths() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let first = makeDriveInfo(at: URL(fileURLWithPath: "/same"), name: "First")
        let duplicate = makeDriveInfo(at: URL(fileURLWithPath: "/same"), name: "Duplicate")
        let second = makeDriveInfo(at: URL(fileURLWithPath: "/other"), name: "Second")

        viewModel.addDestinations([first, duplicate, second])

        #expect(viewModel.destinationDrives.map(\.name) == ["First", "Second"])
    }

    @Test func addDestinationsWithOnlyDuplicatesKeepsProgress() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let drive = makeDriveInfo(at: URL(fileURLWithPath: "/same"))
        viewModel.addDestinations([drive])
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.addDestinations([makeDriveInfo(at: URL(fileURLWithPath: "/same"))])

        #expect(viewModel.transferProgress[0] != nil)
    }

    @Test func addingANewDestinationClearsStaleProgress() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.addDestinations([makeDriveInfo(at: URL(fileURLWithPath: "/new"))])

        #expect(viewModel.transferProgress.isEmpty)
    }

    @Test func removeDestinationRemovesTheRequestedDriveAndClearsProgress() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/first")),
            makeDriveInfo(at: URL(fileURLWithPath: "/second")),
            makeDriveInfo(at: URL(fileURLWithPath: "/third"))
        ])
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.removeDestination(at: 1)

        #expect(viewModel.destinationDrives.map(\.path) == ["/first", "/third"])
        #expect(viewModel.transferProgress.isEmpty)
    }

    @Test func removeDestinationOutOfRangeIsANoOp() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.addDestinations([makeDriveInfo(at: URL(fileURLWithPath: "/only"))])
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.removeDestination(at: -1)
        viewModel.removeDestination(at: 1)

        #expect(viewModel.destinationDrives.map(\.path) == ["/only"])
        #expect(viewModel.transferProgress[0] != nil)
    }

    @Test func canTransferRequiresBothSourceAndDestination() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        #expect(!viewModel.canTransfer)

        viewModel.sourceDrive = makeDriveInfo(at: URL(fileURLWithPath: "/source"))
        #expect(!viewModel.canTransfer)

        viewModel.addDestinations([makeDriveInfo(at: URL(fileURLWithPath: "/destination"))])
        #expect(viewModel.canTransfer)

        viewModel.removeDestination(at: 0)
        #expect(!viewModel.canTransfer)
    }

    @Test func clearSourceRemovesSourceAndProgress() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = makeDriveInfo(at: URL(fileURLWithPath: "/source"))
        viewModel.addDestinations([makeDriveInfo(at: URL(fileURLWithPath: "/destination"))])
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.clearSource()

        #expect(viewModel.sourceDrive == nil)
        #expect(viewModel.transferProgress.isEmpty)
    }
}

private final class TransferHookGate: @unchecked Sendable {
    let reached = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
}
