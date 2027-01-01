import Foundation
import SwiftUI
import Combine

protocol SettingsStore: AnyObject {
    func data(forKey key: String) -> Data?
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func register(defaults: [String: Any])
}

extension UserDefaults: SettingsStore {}

@MainActor
class AppSettings: ObservableObject {
    static let shared = AppSettings(store: UserDefaults.standard)

    private enum Keys {
        static let ignoredExtensions = "ignoredExtensions"
        static let ignoredExtensionsEnabled = "ignoredExtensionsEnabled"
        static let showMenuBarIcon = "showMenuBarIcon"
        static let collapseFolderStructure = "collapseFolderStructure"
        static let collapsedFolderLocation = "collapsedFolderLocation"
        static let autoSetSourceFromDiskName = "autoSetSourceFromDiskNameEnabled"
        static let autoSourceDiskNamePatterns = "autoSourceDiskNamePatterns"
        static let ejectSourceWhenTransferCompleted = "ejectSourceWhenTransferCompleted"
        static let writeTransferLogToDestination = "writeTransferLogToDestination"
        static let verificationMode = "verificationMode"
    }

    private enum Defaults {
        static let ignoredExtensions: Set<String> = ["lrf", "lrv", "thm", "xml", "xmp"]
        static let ignoredExtensionsEnabled = true
        static let showMenuBarIcon = true
        static let collapseFolderStructure = false
        static let collapsedFolderLocation: CollapsedFolderLocation = .sourceFolder
        static let autoSetSourceFromDiskName = false
        static let autoSourceDiskNamePatterns = AutoSourceDiskMatcher.defaultPatterns
        static let ejectSourceWhenTransferCompleted = false
        static let writeTransferLogToDestination = true
        static let verificationMode: VerificationMode = .source

        static var registration: [String: Any] {
            var values: [String: Any] = [
                Keys.ignoredExtensionsEnabled: ignoredExtensionsEnabled,
                Keys.showMenuBarIcon: showMenuBarIcon,
                Keys.collapseFolderStructure: collapseFolderStructure,
                Keys.collapsedFolderLocation: collapsedFolderLocation.rawValue,
                Keys.autoSetSourceFromDiskName: autoSetSourceFromDiskName,
                Keys.ejectSourceWhenTransferCompleted: ejectSourceWhenTransferCompleted,
                Keys.writeTransferLogToDestination: writeTransferLogToDestination,
                Keys.verificationMode: verificationMode.rawValue,
            ]
            if let encoded = try? JSONEncoder().encode(Array(ignoredExtensions)) {
                values[Keys.ignoredExtensions] = encoded
            }
            if let encodedPatterns = try? JSONEncoder().encode(Array(autoSourceDiskNamePatterns)) {
                values[Keys.autoSourceDiskNamePatterns] = encodedPatterns
            }
            return values
        }
    }

    @Published var ignoredExtensions: Set<String> = Defaults.ignoredExtensions {
        didSet { save() }
    }
    @Published var ignoredExtensionsEnabled: Bool = Defaults.ignoredExtensionsEnabled {
        didSet { save() }
    }
    @Published var showMenuBarIcon: Bool = Defaults.showMenuBarIcon {
        didSet { save() }
    }
    @Published var collapseFolderStructure: Bool = Defaults.collapseFolderStructure {
        didSet { save() }
    }
    @Published var collapsedFolderLocation: CollapsedFolderLocation = Defaults.collapsedFolderLocation {
        didSet { save() }
    }
    @Published var autoSetSourceFromDiskName: Bool = Defaults.autoSetSourceFromDiskName {
        didSet { save() }
    }
    @Published var autoSourceDiskNamePatterns: Set<String> = Defaults.autoSourceDiskNamePatterns {
        didSet { save() }
    }
    @Published var ejectSourceWhenTransferCompleted: Bool = Defaults.ejectSourceWhenTransferCompleted {
        didSet { save() }
    }
    @Published var writeTransferLogToDestination: Bool = Defaults.writeTransferLogToDestination {
        didSet { save() }
    }
    @Published var verificationMode: VerificationMode = Defaults.verificationMode {
        didSet { save() }
    }

    private let store: SettingsStore
    private var isLoading = true

    init(store: SettingsStore) {
        self.store = store
        store.register(defaults: Defaults.registration)
        load()
    }

    private func load() {
        if let data = store.data(forKey: Keys.ignoredExtensions),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            ignoredExtensions = Set(decoded)
        } else {
            ignoredExtensions = Defaults.ignoredExtensions
        }
        ignoredExtensionsEnabled = store.object(forKey: Keys.ignoredExtensionsEnabled) as? Bool
            ?? Defaults.ignoredExtensionsEnabled

        showMenuBarIcon = store.object(forKey: Keys.showMenuBarIcon) as? Bool
            ?? Defaults.showMenuBarIcon
        collapseFolderStructure = store.object(forKey: Keys.collapseFolderStructure) as? Bool
            ?? Defaults.collapseFolderStructure
        if let rawValue = store.object(forKey: Keys.collapsedFolderLocation) as? String,
           let location = CollapsedFolderLocation(rawValue: rawValue) {
            collapsedFolderLocation = location
        } else {
            collapsedFolderLocation = Defaults.collapsedFolderLocation
        }
        autoSetSourceFromDiskName = store.object(forKey: Keys.autoSetSourceFromDiskName) as? Bool
            ?? Defaults.autoSetSourceFromDiskName
        if let data = store.data(forKey: Keys.autoSourceDiskNamePatterns),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            autoSourceDiskNamePatterns = Set(decoded)
        } else if let legacy = store.object(forKey: Keys.autoSourceDiskNamePatterns) as? String {
            autoSourceDiskNamePatterns = Set(AutoSourceDiskMatcher.patterns(from: legacy))
        } else {
            autoSourceDiskNamePatterns = Defaults.autoSourceDiskNamePatterns
        }
        ejectSourceWhenTransferCompleted = store.object(forKey: Keys.ejectSourceWhenTransferCompleted) as? Bool
            ?? Defaults.ejectSourceWhenTransferCompleted
        writeTransferLogToDestination = store.object(forKey: Keys.writeTransferLogToDestination) as? Bool
            ?? Defaults.writeTransferLogToDestination
        if let rawValue = store.object(forKey: Keys.verificationMode) as? String,
           let mode = VerificationMode(rawValue: rawValue) {
            verificationMode = mode
        } else {
            verificationMode = Defaults.verificationMode
        }
        isLoading = false
    }

    private func save() {
        guard !isLoading else { return }
        if let encoded = try? JSONEncoder().encode(Array(ignoredExtensions)) {
            store.set(encoded, forKey: Keys.ignoredExtensions)
        }
        store.set(ignoredExtensionsEnabled, forKey: Keys.ignoredExtensionsEnabled)
        store.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
        store.set(collapseFolderStructure, forKey: Keys.collapseFolderStructure)
        store.set(collapsedFolderLocation.rawValue, forKey: Keys.collapsedFolderLocation)
        store.set(autoSetSourceFromDiskName, forKey: Keys.autoSetSourceFromDiskName)
        if let encodedPatterns = try? JSONEncoder().encode(Array(autoSourceDiskNamePatterns.sorted())) {
            store.set(encodedPatterns, forKey: Keys.autoSourceDiskNamePatterns)
        }
        store.set(ejectSourceWhenTransferCompleted, forKey: Keys.ejectSourceWhenTransferCompleted)
        store.set(writeTransferLogToDestination, forKey: Keys.writeTransferLogToDestination)
        store.set(verificationMode.rawValue, forKey: Keys.verificationMode)
    }

    var folderLayoutMode: FolderLayoutMode {
        guard collapseFolderStructure else { return .original }
        return collapsedFolderLocation.folderLayoutMode
    }

    var effectiveIgnoredExtensions: Set<String> {
        ignoredExtensionsEnabled ? ignoredExtensions : []
    }

    func addExtension(_ ext: String) {
        var cleanExt = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanExt.hasPrefix(".") {
            cleanExt = String(cleanExt.dropFirst())
        }
        let normalizedExt = cleanExt.lowercased()
        guard !normalizedExt.isEmpty, !ignoredExtensions.contains(normalizedExt) else { return }
        ignoredExtensions.insert(normalizedExt)
    }

    func removeExtension(_ ext: String) {
        ignoredExtensions.remove(ext.lowercased())
    }

    func addAutoSourceDiskPattern(_ pattern: String) {
        let cleanPattern = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPattern.isEmpty,
              !autoSourceDiskNamePatterns.contains(where: {
                  $0.caseInsensitiveCompare(cleanPattern) == .orderedSame
              }) else { return }
        autoSourceDiskNamePatterns.insert(cleanPattern)
    }

    func removeAutoSourceDiskPattern(_ pattern: String) {
        autoSourceDiskNamePatterns.remove(pattern)
    }

    nonisolated static func shouldIgnoreFile(_ url: URL, ignoredExtensions: Set<String>) -> Bool {
        ignoredExtensions.contains(url.pathExtension.lowercased())
    }
}
