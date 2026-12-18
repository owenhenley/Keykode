import Foundation
import SwiftUI
import Combine

protocol SettingsStore: AnyObject {
    func data(forKey: String) -> Data?
    func object(forKey: String) -> Any?
    func set(_ value: Any?, forKey: String)
}

extension UserDefaults: SettingsStore {}

@MainActor
class AppSettings: ObservableObject {
    static let shared = AppSettings(store: UserDefaults.standard)

    @Published var ignoredExtensions: Set<String> = Set(["xml", "lrf"]) {
        didSet { save() }
    }
    @Published var showMenuBarIcon: Bool = false {
        didSet { save() }
    }
    @Published var collapseFolderStructure: Bool = false {
        didSet { save() }
    }
    @Published var verificationMode: VerificationMode = .source {
        didSet {
            guard !isLoading else { return }
            if verificationMode != .sourceAndDestination, createASCMHL {
                createASCMHL = false
            }
            save()
        }
    }
    @Published var createASCMHL: Bool = false {
        didSet {
            guard !isLoading else { return }
            if createASCMHL, verificationMode != .sourceAndDestination {
                verificationMode = .sourceAndDestination
            }
            save()
        }
    }

    private let userDefaultsKey = "ignoredExtensions"
    private let menuBarKey = "showMenuBarIcon"
    private let collapseFolderStructureKey = "collapseFolderStructure"
    private let verificationModeKey = "verificationMode"
    private let createASCMHLKey = "createASCMHL"
    private let store: SettingsStore
    private var isLoading = true

    init(store: SettingsStore) {
        self.store = store
        load()
    }

    private func load() {
        if let data = store.data(forKey: userDefaultsKey),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            ignoredExtensions = Set(decoded)
        }

        showMenuBarIcon = store.object(forKey: menuBarKey) as? Bool ?? false
        collapseFolderStructure = store.object(forKey: collapseFolderStructureKey) as? Bool ?? false
        if let rawValue = store.object(forKey: verificationModeKey) as? String {
            verificationMode = VerificationMode(rawValue: rawValue) ?? .source
        }
        createASCMHL = store.object(forKey: createASCMHLKey) as? Bool ?? false
        isLoading = false
        if createASCMHL, verificationMode != .sourceAndDestination {
            createASCMHL = false
        }
    }

    private func save() {
        guard !isLoading else { return }
        if let encoded = try? JSONEncoder().encode(Array(ignoredExtensions)) {
            store.set(encoded, forKey: userDefaultsKey)
        }
        store.set(showMenuBarIcon, forKey: menuBarKey)
        store.set(collapseFolderStructure, forKey: collapseFolderStructureKey)
        store.set(verificationMode.rawValue, forKey: verificationModeKey)
        store.set(createASCMHL, forKey: createASCMHLKey)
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

    func shouldIgnoreFile(_ url: URL) -> Bool {
        Self.shouldIgnoreFile(url, ignoredExtensions: ignoredExtensions)
    }

    nonisolated static func shouldIgnoreFile(_ url: URL, ignoredExtensions: Set<String>) -> Bool {
        ignoredExtensions.contains(url.pathExtension.lowercased())
    }
}
