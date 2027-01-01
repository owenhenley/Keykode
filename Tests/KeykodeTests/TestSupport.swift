import Foundation
@testable import Keykode

final class InMemorySettingsStore: SettingsStore {
    private var values: [String: Any] = [:]
    private var registeredDefaults: [String: Any] = [:]

    func data(forKey key: String) -> Data? {
        (values[key] ?? registeredDefaults[key]) as? Data
    }

    func object(forKey key: String) -> Any? {
        values[key] ?? registeredDefaults[key]
    }

    func set(_ value: Any?, forKey key: String) {
        if let value {
            values[key] = value
        } else {
            values.removeValue(forKey: key)
        }
    }

    func register(defaults: [String: Any]) {
        registeredDefaults.merge(defaults) { _, new in new }
    }

    func removeAll() {
        values.removeAll()
        registeredDefaults.removeAll()
    }
}

struct RecordedTransferLog: Equatable {
    let originalFileName: String
    let contents: String
}

final class InMemoryTransferLogHistoryStore: TransferLogHistoryStoring {
    private(set) var recordedLogs: [RecordedTransferLog] = []

    func record(contents: String, originalFileName: String) {
        recordedLogs.append(
            RecordedTransferLog(originalFileName: originalFileName, contents: contents)
        )
    }

    func loadEntries() -> [TransferLogEntry] {
        []
    }
}

@MainActor
final class TransferViewModelTestContext {
    let viewModel: TransferViewModel
    let logHistoryStore: InMemoryTransferLogHistoryStore
    private let store: InMemorySettingsStore

    init(
        ignoredExtensions: Set<String>? = nil,
        collapseFolderStructure: Bool? = nil,
        collapsedFolderLocation: CollapsedFolderLocation? = nil,
        verificationMode: VerificationMode? = nil,
        initialEstimatedTimeRemaining: TimeInterval? = nil,
        copyEngine: CopyEngine? = nil,
        logWriter: ((String, URL) throws -> Void)? = nil,
        ejectVolume: (@MainActor (URL) -> Void)? = nil
    ) {
        store = InMemorySettingsStore()
        let settings = AppSettings(store: store)
        if let ignoredExtensions {
            settings.ignoredExtensions = ignoredExtensions
        }
        if let collapseFolderStructure {
            settings.collapseFolderStructure = collapseFolderStructure
        }
        if let collapsedFolderLocation {
            settings.collapsedFolderLocation = collapsedFolderLocation
        }
        if let verificationMode {
            settings.verificationMode = verificationMode
        }
        let eject = ejectVolume ?? { _ in }
        let history = InMemoryTransferLogHistoryStore()
        logHistoryStore = history
        if let logWriter {
            viewModel = TransferViewModel(
                settings: settings,
                copyEngine: copyEngine,
                logWriter: logWriter,
                logHistoryStore: history,
                initialEstimatedTimeRemaining: initialEstimatedTimeRemaining,
                ejectVolume: eject
            )
        } else {
            viewModel = TransferViewModel(
                settings: settings,
                copyEngine: copyEngine,
                logHistoryStore: history,
                initialEstimatedTimeRemaining: initialEstimatedTimeRemaining,
                ejectVolume: eject
            )
        }
    }

    func cleanUp() {
        store.removeAll()
    }
}

@MainActor
final class FakeAutoSourceSelector: AutoSourceSelecting {
    private(set) var startedViewModel: TransferViewModel?
    private(set) var startCount = 0
    private(set) var stopCount = 0

    func start(viewModel: TransferViewModel) {
        startCount += 1
        startedViewModel = viewModel
    }

    func stop() {
        stopCount += 1
    }
}

@MainActor
final class AppSettingsTestContext {
    let settings: AppSettings
    private let store: InMemorySettingsStore

    init() {
        store = InMemorySettingsStore()
        settings = AppSettings(store: store)
    }

    func cleanUp() {
        store.removeAll()
    }
}

struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeykodeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

func makeDriveInfo(
    at url: URL,
    name: String? = nil,
    size: Int64 = 0,
    isDirectory: Bool = true
) -> DriveInfo {
    DriveInfo(
        name: name ?? url.lastPathComponent,
        path: url.path,
        size: size,
        url: url,
        isDirectory: isDirectory
    )
}

func requireDriveInfo(at url: URL) throws -> DriveInfo {
    guard let driveInfo = DriveInfo.from(url: url) else {
        throw TestSupportError.driveInfoUnavailable(url)
    }
    return driveInfo
}

enum TestSupportError: LocalizedError {
    case driveInfoUnavailable(URL)

    var errorDescription: String? {
        switch self {
        case .driveInfoUnavailable(let url):
            return "Could not read drive information for \(url.path)"
        }
    }
}

func makeTransferProgress(
    totalFiles: Int = 1,
    currentFileIndex: Int = 0,
    transferBytes: Int64 = 0,
    totalBytes: Int64 = 1,
    verificationBytes: Int64 = 0,
    state: TransferState = .transferring
) -> TransferProgress {
    TransferProgress(
        totalFiles: totalFiles,
        currentFileIndex: currentFileIndex,
        transferBytes: transferBytes,
        totalBytes: totalBytes,
        verificationBytes: verificationBytes,
        state: state
    )
}

func createFile(_ data: Data, at url: URL) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try data.write(to: url)
}

func filesInDirectory(_ directory: URL) -> [URL] {
    let enumerator = FileManager.default.enumerator(
        at: directory,
        includingPropertiesForKeys: [.isDirectoryKey],
        options: []
    )
    return enumerator?.compactMap { item in
        guard let url = item as? URL,
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == false else {
            return nil
        }
        return url
    } ?? []
}

func directoriesInDirectory(_ directory: URL) -> [URL] {
    let enumerator = FileManager.default.enumerator(
        at: directory,
        includingPropertiesForKeys: [.isDirectoryKey],
        options: []
    )
    return enumerator?.compactMap { item in
        guard let url = item as? URL,
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            return nil
        }
        return url
    } ?? []
}

func relativePath(of url: URL, in directory: URL) -> String {
    let rootComponents = directory.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    let fileComponents = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    precondition(fileComponents.starts(with: rootComponents))
    return fileComponents.dropFirst(rootComponents.count).joined(separator: "/")
}

func checksumLogs(in directory: URL) -> [URL] {
    filesInDirectory(directory).filter {
        $0.lastPathComponent.hasPrefix("Keykode_") && $0.pathExtension == "log"
    }
}

func partialFiles(in directory: URL) -> [URL] {
    filesInDirectory(directory).filter {
    $0.lastPathComponent.hasSuffix(".keykode-partial")
    }
}

func linesInLogSection(_ section: String, log: String) -> [String] {
    let lines = log.components(separatedBy: "\n")
    let marker = "== \(section) =="
    guard let markerIndex = lines.firstIndex(of: marker) else { return [] }
    return lines.dropFirst(markerIndex + 1)
        .prefix { !$0.isEmpty && !$0.hasPrefix("== ") }
        .map { $0 }
}

func logEntryCount(_ lines: [String]) -> Int {
    lines == ["(none)"] ? 0 : lines.count
}
