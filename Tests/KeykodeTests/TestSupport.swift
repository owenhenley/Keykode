import Foundation
import KeykodeTestResources
@testable import Keykode

final class InMemorySettingsStore: SettingsStore {
    private var values: [String: Any] = [:]

    func data(forKey key: String) -> Data? {
        values[key] as? Data
    }

    func object(forKey key: String) -> Any? {
        values[key]
    }

    func set(_ value: Any?, forKey key: String) {
        if let value {
            values[key] = value
        } else {
            values.removeValue(forKey: key)
        }
    }

    func removeAll() {
        values.removeAll()
    }
}

@MainActor
final class TransferViewModelTestContext {
    let viewModel: TransferViewModel
    private let store: InMemorySettingsStore

    init(
        ignoredExtensions: Set<String>? = nil,
        collapseFolderStructure: Bool? = nil,
        verificationMode: VerificationMode? = nil,
        createASCMHL: Bool? = nil,
        initialEstimatedTimeRemaining: TimeInterval? = nil,
        copyEngine: CopyEngine? = nil,
        logWriter: ((String, URL) throws -> Void)? = nil
    ) {
        store = InMemorySettingsStore()
        let settings = AppSettings(store: store)
        if let ignoredExtensions {
            settings.ignoredExtensions = ignoredExtensions
        }
        if let collapseFolderStructure {
            settings.collapseFolderStructure = collapseFolderStructure
        }
        if let verificationMode {
            settings.verificationMode = verificationMode
        }
        if let createASCMHL {
            settings.createASCMHL = createASCMHL
        }
        if let logWriter {
            viewModel = TransferViewModel(
                settings: settings,
                copyEngine: copyEngine,
                logWriter: logWriter,
                initialEstimatedTimeRemaining: initialEstimatedTimeRemaining
            )
        } else {
            viewModel = TransferViewModel(
                settings: settings,
                copyEngine: copyEngine,
                initialEstimatedTimeRemaining: initialEstimatedTimeRemaining
            )
        }
    }

    func cleanUp() {
        store.removeAll()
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
    case schemaUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .driveInfoUnavailable(let url):
            return "Could not read drive information for \(url.path)"
        case .schemaUnavailable(let name):
            return "Could not find the vendored ASC MHL schema \(name).xsd"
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

func validateASCMHLXML(at documentURL: URL, schemaName: String) throws -> (status: Int32, output: String) {
    let schemaURL = [
        KeykodeTestResources.bundle.url(forResource: schemaName, withExtension: "xsd", subdirectory: "ascmhl"),
        KeykodeTestResources.bundle.url(forResource: schemaName, withExtension: "xsd"),
    ].compactMap { $0 }.first
    guard let schemaURL else {
        throw TestSupportError.schemaUnavailable(schemaName)
    }

    let process = Process()
    let outputPipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xmllint")
    process.arguments = [
        "--nonet",
        "--noout",
        "--schema",
        schemaURL.path,
        documentURL.path,
    ]
    process.standardOutput = outputPipe
    process.standardError = outputPipe
    try process.run()
    process.waitUntilExit()
    let output = String(
        data: outputPipe.fileHandleForReading.readDataToEndOfFile(),
        encoding: .utf8
    ) ?? ""
    return (process.terminationStatus, output)
}

func hexString(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined()
}
