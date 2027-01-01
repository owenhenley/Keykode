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
        #expect(viewModel.lastTransferCompletion == TransferCompletionSummary(
            outcome: .cancelled(manually: true),
            sourceNames: ["Source"],
            destinationNames: ["Destination"],
            fileCount: 1,
            byteCount: 4_096
        ))
    }

    @Test func addDestinationsCapsAtFiveAndPreservesOrder() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let drives = (1...7).map { index in
            makeDriveInfo(at: URL(fileURLWithPath: "/drive\(index)"), name: "Drive \(index)")
        }

        viewModel.addDestinations(drives)

        #expect(TransferViewModel.maxDestinations == 5)
        #expect(viewModel.destinationDrives.count == TransferViewModel.maxDestinations)
        #expect(viewModel.destinationDrives.map(\.name) == ["Drive 1", "Drive 2", "Drive 3", "Drive 4", "Drive 5"])
    }

    @Test func addSourcesCapsAtFiveSkipsDuplicatesAndRemovesByIndex() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let drives = (1...7).map { index in
            makeDriveInfo(at: URL(fileURLWithPath: "/source\(index)"), name: "Source \(index)")
        }

        viewModel.addSources(drives)
        viewModel.addSources([makeDriveInfo(at: URL(fileURLWithPath: "/source1"), name: "Duplicate")])

        #expect(TransferViewModel.maxSources == 5)
        #expect(viewModel.sourceDrives.map(\.name) == ["Source 1", "Source 2", "Source 3", "Source 4", "Source 5"])

        viewModel.removeSource(at: 1)
        #expect(viewModel.sourceDrives.map(\.name) == ["Source 1", "Source 3", "Source 4", "Source 5"])

        viewModel.removeSource(at: 99)
        #expect(viewModel.sourceDrives.count == 4)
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

    @Test func ejectSourceSettingEjectsVolumeSourceAfterSuccessfulTransfer() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        var ejectedURLs: [URL] = []
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            ejectVolume: { ejectedURLs.append($0) }
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.settings.ejectSourceWhenTransferCompleted = true
        viewModel.sourceDrive = DriveInfo(
            name: "Source",
            path: sourceURL.path,
            size: 0,
            url: sourceURL,
            isDirectory: true,
            isVolume: true
        )
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        #expect(ejectedURLs == [sourceURL])
        #expect(viewModel.lastTransferCompletion == TransferCompletionSummary(
            outcome: .completed,
            sourceNames: ["Source"],
            destinationNames: ["Destination"],
            fileCount: 1,
            byteCount: 4
        ))
    }

    @Test func ejectSourceSettingIsIgnoredWhenDisabledOrNotAVolumeOrFailed() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        var ejectedURLs: [URL] = []
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            ejectVolume: { ejectedURLs.append($0) }
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = DriveInfo(
            name: "Source",
            path: sourceURL.path,
            size: 0,
            url: sourceURL,
            isDirectory: true,
            isVolume: true
        )
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        await viewModel.runTransfer()
        #expect(ejectedURLs.isEmpty)

        viewModel.settings.ejectSourceWhenTransferCompleted = true
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        await viewModel.runTransfer()
        #expect(ejectedURLs.isEmpty)

        let missingSourceURL = temporaryDirectory.url.appendingPathComponent("Missing", isDirectory: true)
        viewModel.sourceDrive = DriveInfo(
            name: "Missing",
            path: missingSourceURL.path,
            size: 0,
            url: missingSourceURL,
            isDirectory: true,
            isVolume: true
        )
        await viewModel.runTransfer()
        #expect(viewModel.showError)
        #expect(ejectedURLs.isEmpty)
    }

    @Test func successfulTransferRecordsLocalTransferLogHistory() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        await viewModel.runTransfer()

        #expect(context.logHistoryStore.recordedLogs.count == 1)
        let log = try #require(context.logHistoryStore.recordedLogs.first)
        #expect(log.originalFileName.hasPrefix("Keykode_Source_"))
        #expect(log.originalFileName.hasSuffix("_success.log"))
        #expect(log.contents.contains("Result:       SUCCESS"))
        #expect(log.contents.contains("Destination:  \(destinationURL.path)"))
    }

    @Test func disabledDestinationLogStillRecordsLocalTransferLogHistory() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let context = TransferViewModelTestContext(ignoredExtensions: [])
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.settings.writeTransferLogToDestination = false
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        await viewModel.runTransfer()

        #expect(context.logHistoryStore.recordedLogs.count == 1)
        #expect(context.logHistoryStore.recordedLogs.first?.contents.contains("Result:       SUCCESS") == true)
        let destinationFiles = try FileManager.default.contentsOfDirectory(atPath: destinationURL.path)
        #expect(!destinationFiles.contains { $0.hasSuffix(".log") })
    }

    @Test func failedTransferPublishesFailureCompletion() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: sourceURL.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let failingEngine = CopyEngine(
            chunkSize: 1_024,
            writeOperation: { _, _, _, path in
                throw TransferError.ioError(path: path, operation: "write", reason: "Disk full")
            }
        )
        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            copyEngine: failingEngine
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.sourceDrive = try requireDriveInfo(at: sourceURL)
        viewModel.addDestinations([try requireDriveInfo(at: destinationURL)])

        await viewModel.runTransfer()

        #expect(viewModel.showError)
        #expect(viewModel.lastTransferCompletion?.notificationTitle == "Transfer Failed")
        #expect(viewModel.lastTransferCompletion?.notificationBody.contains("Disk full") == true)
        #expect(viewModel.lastTransferCompletion?.sourceNames == ["Source"])
        #expect(viewModel.lastTransferCompletion?.destinationNames == ["Destination"])
        #expect(viewModel.lastTransferCompletion?.fileCount == 1)
        #expect(viewModel.lastTransferCompletion?.byteCount == 4)
        #expect(context.logHistoryStore.recordedLogs.count == 1)
        #expect(context.logHistoryStore.recordedLogs.first?.contents.contains("Result:       FAILURE") == true)
    }

    @Test func unmountingVolumeClearsMatchingSourceAndDestination() {
        let context = TransferViewModelTestContext()
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        let sourceURL = URL(fileURLWithPath: "/Volumes/CARD")
        let destURL = URL(fileURLWithPath: "/Volumes/DEST")
        let otherURL = URL(fileURLWithPath: "/Volumes/OTHER")
        viewModel.sourceDrive = makeDriveInfo(at: sourceURL, name: "CARD")
        viewModel.addDestinations([
            makeDriveInfo(at: destURL, name: "DEST"),
            makeDriveInfo(at: otherURL, name: "OTHER")
        ])
        viewModel.transferProgress[0] = makeTransferProgress()

        viewModel.handleUnmountedVolume(at: destURL)
        #expect(viewModel.sourceDrive?.name == "CARD")
        #expect(viewModel.destinationDrives.map(\.name) == ["OTHER"])
        #expect(viewModel.transferProgress.isEmpty)

        viewModel.handleUnmountedVolume(at: sourceURL)
        #expect(viewModel.sourceDrive == nil)
    }

    @Test func multipleSourcesFallBackToSourceFoldersAndSuffixDuplicateNames() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let parentA = temporaryDirectory.url.appendingPathComponent("parentA", isDirectory: true)
        let parentB = temporaryDirectory.url.appendingPathComponent("parentB", isDirectory: true)
        let sourceA = parentA.appendingPathComponent("CARD", isDirectory: true)
        let sourceB = parentB.appendingPathComponent("CARD", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("a".utf8), at: sourceA.appendingPathComponent("a.mov"))
        try createFile(Data("b".utf8), at: sourceB.appendingPathComponent("b.mov"))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(
            ignoredExtensions: [],
            collapseFolderStructure: true,
            collapsedFolderLocation: .destinationFolder
        )
        defer { context.cleanUp() }
        let viewModel = context.viewModel
        viewModel.addSources([
            try requireDriveInfo(at: sourceA),
            try requireDriveInfo(at: sourceB)
        ])
        viewModel.addDestinations([try requireDriveInfo(at: destination)])

        await viewModel.runTransfer()

        #expect(!viewModel.showError)
        #expect(try Data(contentsOf: destination.appendingPathComponent("CARD/a.mov")) == Data("a".utf8))
        #expect(try Data(contentsOf: destination.appendingPathComponent("CARD 2/b.mov")) == Data("b".utf8))
    }

}

private final class TransferHookGate: @unchecked Sendable {
    let reached = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
}
