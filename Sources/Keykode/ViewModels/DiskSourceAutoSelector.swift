import AppKit
import Combine
import Foundation

@MainActor
protocol AutoSourceSelecting: AnyObject {
    func start(viewModel: TransferViewModel)
    func stop()
}

@MainActor
final class DiskSourceAutoSelector: AutoSourceSelecting {
    private let settings: AppSettings
    private let notificationCenter: NotificationCenter
    private let mountedVolumeURLs: () -> [URL]
    private let driveLoader: (URL) -> DriveInfo?
    private weak var viewModel: TransferViewModel?
    private var mountObserver: NSObjectProtocol?
    private var unmountObserver: NSObjectProtocol?
    private var cancellables = Set<AnyCancellable>()

    init(
        settings: AppSettings,
        notificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        mountedVolumeURLs: @escaping () -> [URL] = DiskSourceAutoSelector.defaultMountedVolumeURLs,
        driveLoader: @escaping (URL) -> DriveInfo? = {
            DriveDropHandler.driveInfo(from: $0, directoriesOnly: false)
        }
    ) {
        self.settings = settings
        self.notificationCenter = notificationCenter
        self.mountedVolumeURLs = mountedVolumeURLs
        self.driveLoader = driveLoader
    }

    nonisolated static func defaultMountedVolumeURLs() -> [URL] {
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil,
            options: [.skipHiddenVolumes]
        ) ?? []
        return urls.filter { $0.path.hasPrefix("/Volumes/") }
    }

    func start(viewModel: TransferViewModel) {
        self.viewModel = viewModel
        if mountObserver == nil {
            mountObserver = notificationCenter.addObserver(
                forName: NSWorkspace.didMountNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
                MainActor.assumeIsolated {
                    self?.handleMountedVolumeURL(url)
                }
            }
            unmountObserver = notificationCenter.addObserver(
                forName: NSWorkspace.didUnmountNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
                MainActor.assumeIsolated {
                    self?.handleUnmountedVolumeURL(url)
                }
            }
            settings.$autoSetSourceFromDiskName
                .dropFirst()
                .filter { $0 }
                .sink { [weak self] _ in
                    Task { @MainActor in
                        self?.checkMountedVolumes()
                    }
                }
                .store(in: &cancellables)
        }
        checkMountedVolumes()
    }

    func stop() {
        if let mountObserver {
            notificationCenter.removeObserver(mountObserver)
            self.mountObserver = nil
        }
        if let unmountObserver {
            notificationCenter.removeObserver(unmountObserver)
            self.unmountObserver = nil
        }
        cancellables.removeAll()
        viewModel = nil
    }

    func handleMountedVolumeURL(_ url: URL?) {
        guard let url, url.path.hasPrefix("/Volumes/"), let drive = driveLoader(url) else { return }
        if let viewModel, !viewModel.mountedDrives.contains(where: { $0.path == drive.path }) {
            viewModel.mountedDrives.append(drive)
        }
        autoSetSourceIfMatching(drive)
    }

    func handleUnmountedVolumeURL(_ url: URL?) {
        guard let url else { return }
        let path = url.standardizedFileURL.path
        viewModel?.mountedDrives.removeAll { drive in
            drive.path == path || drive.url.standardizedFileURL.path == path
        }
        viewModel?.handleUnmountedVolume(at: url)
    }

    func checkMountedVolumes() {
        guard let viewModel else { return }
        var drives: [DriveInfo] = []
        for url in mountedVolumeURLs() {
            guard let drive = driveLoader(url),
                  !drives.contains(where: { $0.path == drive.path }) else { continue }
            drives.append(drive)
        }
        viewModel.mountedDrives = drives
        for drive in drives {
            autoSetSourceIfMatching(drive)
        }
    }

    @discardableResult
    private func autoSetSourceIfMatching(_ drive: DriveInfo) -> Bool {
        guard settings.autoSetSourceFromDiskName,
              let viewModel,
              !viewModel.isTransferring,
              viewModel.sourceDrives.count < TransferViewModel.maxSources,
              !viewModel.sourceDrives.contains(where: { $0.path == drive.path }),
              !viewModel.destinationDrives.contains(where: { $0.path == drive.path }),
              AutoSourceDiskMatcher.matches(
                  diskName: drive.name,
                  patterns: settings.autoSourceDiskNamePatterns
              )
        else { return false }
        viewModel.addSources([drive])
        return true
    }
}
