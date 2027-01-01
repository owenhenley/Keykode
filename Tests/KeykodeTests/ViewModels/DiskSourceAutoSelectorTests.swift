import AppKit
import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct DiskSourceAutoSelectorTests {
    @Test func mountedVolumeMatchingPatternBecomesSource() async throws {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = true
        let viewModel = TransferViewModel(settings: settings)
        let center = NotificationCenter()
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: center,
            mountedVolumeURLs: { [] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }
        selector.start(viewModel: viewModel)

        center.post(
            name: NSWorkspace.didMountNotification,
            object: nil,
            userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: "/Volumes/ARRI UDF")]
        )
        try await Task.sleep(for: .milliseconds(20))

        #expect(viewModel.sourceDrive?.name == "ARRI UDF")
    }

    @Test func allMatchingMountedVolumesAtLaunchBecomeSources() {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = true
        let viewModel = TransferViewModel(settings: settings)
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: NotificationCenter(),
            mountedVolumeURLs: {
                [
                    URL(fileURLWithPath: "/Volumes/A001_C001"),
                    URL(fileURLWithPath: "/Volumes/B002_C002"),
                    URL(fileURLWithPath: "/Volumes/UNRELATED")
                ]
            },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }

        selector.start(viewModel: viewModel)

        #expect(viewModel.sourceDrives.map(\.name) == ["A001_C001", "B002_C002"])
    }

    @Test func existingSourcesArePreservedAndDuplicatesAreIgnored() {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = true
        let viewModel = TransferViewModel(settings: settings)
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: NotificationCenter(),
            mountedVolumeURLs: { [] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }
        selector.start(viewModel: viewModel)

        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/UNRELATED"))
        #expect(viewModel.sourceDrives.isEmpty)

        let manualSource = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/MANUAL"), name: "MANUAL")
        viewModel.sourceDrive = manualSource
        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/UNTITLED"))
        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/UNTITLED"))
        #expect(viewModel.sourceDrives.map(\.name) == ["MANUAL", "UNTITLED"])

        viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/ARRI UDF"), name: "ARRI UDF")
        ])
        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/ARRI UDF"))
        #expect(!viewModel.sourceDrives.contains(where: { $0.name == "ARRI UDF" }))
    }

    @Test func disabledTogglePreventsAutoSourceAndEnablingItChecksMountedVolumes() async throws {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = false
        let viewModel = TransferViewModel(settings: settings)
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: NotificationCenter(),
            mountedVolumeURLs: { [URL(fileURLWithPath: "/Volumes/UNTITLED")] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }

        selector.start(viewModel: viewModel)
        #expect(viewModel.sourceDrive == nil)

        settings.autoSetSourceFromDiskName = true
        try await Task.sleep(for: .milliseconds(20))
        #expect(viewModel.sourceDrive?.name == "UNTITLED")
    }

    @Test func customPatternsAndTransferringStateAreRespected() {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = true
        settings.autoSourceDiskNamePatterns = Set(["CARD*"])
        let viewModel = TransferViewModel(settings: settings)
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: NotificationCenter(),
            mountedVolumeURLs: { [] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }
        selector.start(viewModel: viewModel)

        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/UNTITLED"))
        #expect(viewModel.sourceDrive == nil)
        viewModel.isTransferring = true
        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/CARD_A"))
        #expect(viewModel.sourceDrive == nil)
        viewModel.isTransferring = false
        selector.handleMountedVolumeURL(URL(fileURLWithPath: "/Volumes/CARD_A"))
        #expect(viewModel.sourceDrive?.name == "CARD_A")
    }

    @Test func unmountNotificationClearsMatchingDrivesFromUI() async throws {
        let settings = AppSettings(store: InMemorySettingsStore())
        let viewModel = TransferViewModel(settings: settings)
        let center = NotificationCenter()
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: center,
            mountedVolumeURLs: { [] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        defer { selector.stop() }
        selector.start(viewModel: viewModel)
        viewModel.sourceDrive = makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/CARD"), name: "CARD")
        viewModel.addDestinations([
            makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/DEST"), name: "DEST")
        ])

        center.post(
            name: NSWorkspace.didUnmountNotification,
            object: nil,
            userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: "/Volumes/DEST")]
        )
        try await Task.sleep(for: .milliseconds(20))
        #expect(viewModel.destinationDrives.isEmpty)
        #expect(viewModel.sourceDrive?.name == "CARD")

        center.post(
            name: NSWorkspace.didUnmountNotification,
            object: nil,
            userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: "/Volumes/CARD")]
        )
        try await Task.sleep(for: .milliseconds(20))
        #expect(viewModel.sourceDrive == nil)
    }

    @Test func stoppingRemovesTheMountObserver() async throws {
        let settings = AppSettings(store: InMemorySettingsStore())
        settings.autoSetSourceFromDiskName = true
        let viewModel = TransferViewModel(settings: settings)
        let center = NotificationCenter()
        let selector = DiskSourceAutoSelector(
            settings: settings,
            notificationCenter: center,
            mountedVolumeURLs: { [] },
            driveLoader: { makeDriveInfo(at: $0, name: $0.lastPathComponent) }
        )
        selector.start(viewModel: viewModel)
        selector.stop()

        center.post(
            name: NSWorkspace.didMountNotification,
            object: nil,
            userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: "/Volumes/UNTITLED")]
        )
        try await Task.sleep(for: .milliseconds(20))

        #expect(viewModel.sourceDrive == nil)
    }
}
