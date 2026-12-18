import Foundation
import Testing
@testable import Keykode

private struct UserDefaultsSettingsSnapshot {
    let ignoredExtensions: Set<String>
    let showMenuBarIcon: Bool
    let collapseFolderStructure: Bool
    let verificationMode: VerificationMode
    let createASCMHL: Bool
}

@MainActor
private func userDefaultsRoundTrip(suiteName: String) -> UserDefaultsSettingsSnapshot {
    let defaultsA = UserDefaults(suiteName: suiteName)!
    let settingsA = AppSettings(store: defaultsA)
    settingsA.ignoredExtensions = Set(["xml", "mov"])
    settingsA.showMenuBarIcon = true
    settingsA.collapseFolderStructure = true
    settingsA.createASCMHL = true
    _ = defaultsA.synchronize()

    let defaultsB = UserDefaults(suiteName: suiteName)!
    let settingsB = AppSettings(store: defaultsB)
    return UserDefaultsSettingsSnapshot(
        ignoredExtensions: settingsB.ignoredExtensions,
        showMenuBarIcon: settingsB.showMenuBarIcon,
        collapseFolderStructure: settingsB.collapseFolderStructure,
        verificationMode: settingsB.verificationMode,
        createASCMHL: settingsB.createASCMHL
    )
}

@Suite
struct AppSettingsTests {
    @MainActor
    @Test func defaultsWhenUnset() {
        let settings = AppSettings(store: InMemorySettingsStore())

        #expect(settings.ignoredExtensions == Set(["xml", "lrf"]))
        #expect(!settings.showMenuBarIcon)
        #expect(!settings.collapseFolderStructure)
        #expect(settings.verificationMode == .source)
        #expect(!settings.createASCMHL)
    }

    @MainActor
    @Test func addExtensionNormalizesAndIgnoresEmptyOrDuplicateValues() {
        let settings = AppSettings(store: InMemorySettingsStore())

        settings.addExtension("  .Mkv  ")
        settings.addExtension("MP4")
        let beforeDuplicate = settings.ignoredExtensions
        settings.addExtension("mkv")
        settings.addExtension("")
        settings.addExtension("   ")

        #expect(settings.ignoredExtensions == Set(["xml", "lrf", "mkv", "mp4"]))
        #expect(settings.ignoredExtensions == beforeDuplicate)
    }

    @MainActor
    @Test func removeExtensionIsCaseInsensitive() {
        let settings = AppSettings(store: InMemorySettingsStore())

        settings.addExtension("ZIP")
        settings.removeExtension("zIp")

        #expect(!settings.ignoredExtensions.contains("zip"))
    }

    @MainActor
    @Test func shouldIgnoreFileUsesCaseInsensitiveLastExtension() {
        let settings = AppSettings(store: InMemorySettingsStore())

        #expect(settings.shouldIgnoreFile(URL(fileURLWithPath: "/tmp/report.XML")))
        #expect(settings.shouldIgnoreFile(URL(fileURLWithPath: "/tmp/archive.part.LrF")))
        #expect(!settings.shouldIgnoreFile(URL(fileURLWithPath: "/tmp/README")))
        #expect(!settings.shouldIgnoreFile(URL(fileURLWithPath: "/tmp/video.mp4")))
    }

    @MainActor
    @Test func settingsPersistAcrossInstancesUsingTheSameInMemoryStore() {
        let store = InMemorySettingsStore()
        let settingsA = AppSettings(store: store)

        settingsA.addExtension(".mov")
        settingsA.showMenuBarIcon = true
        settingsA.collapseFolderStructure = true
        settingsA.createASCMHL = true

        let settingsB = AppSettings(store: store)
        #expect(settingsB.ignoredExtensions == Set(["xml", "lrf", "mov"]))
        #expect(settingsB.showMenuBarIcon)
        #expect(settingsB.collapseFolderStructure)
        #expect(settingsB.verificationMode == .sourceAndDestination)
        #expect(settingsB.createASCMHL)

        settingsA.showMenuBarIcon = false
        settingsA.collapseFolderStructure = false
        settingsA.createASCMHL = false
        let settingsC = AppSettings(store: store)
        #expect(!settingsC.showMenuBarIcon)
        #expect(!settingsC.collapseFolderStructure)
        #expect(!settingsC.createASCMHL)
    }

    // Uses one fixed suite name so repeated runs reuse (and clear) a single preferences
    // domain instead of leaving a new KeykodeTests.<UUID>.plist behind every run.
    @MainActor
    @Test func userDefaultsStoreRoundTrips() {
        let suiteName = "KeykodeTests.UserDefaultsRoundTrip"
        UserDefaults(suiteName: suiteName)!.removePersistentDomain(forName: suiteName)
        defer { UserDefaults(suiteName: suiteName)!.removePersistentDomain(forName: suiteName) }

        let settings = userDefaultsRoundTrip(suiteName: suiteName)
        #expect(settings.ignoredExtensions == Set(["xml", "mov"]))
        #expect(settings.showMenuBarIcon)
        #expect(settings.collapseFolderStructure)
        #expect(settings.verificationMode == .sourceAndDestination)
        #expect(settings.createASCMHL)
    }

    @MainActor
    @Test func corruptIgnoredExtensionsFallBackToDefaults() {
        let store = InMemorySettingsStore()
        store.set(Data([0xFF, 0x00, 0xA5]), forKey: "ignoredExtensions")

        let settings = AppSettings(store: store)

        #expect(settings.ignoredExtensions == Set(["xml", "lrf"]))
    }

    @MainActor
    @Test func verificationModeDefaultsToSourceAndPersistsEveryCase() {
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)

        #expect(settings.verificationMode == .source)
        for mode in VerificationMode.allCases {
            settings.verificationMode = mode
            #expect(store.object(forKey: "verificationMode") as? String == mode.rawValue)
            #expect(AppSettings(store: store).verificationMode == mode)
        }
    }

    @MainActor
    @Test func unknownVerificationModeFallsBackToSource() {
        let store = InMemorySettingsStore()
        store.set("unrecognized-mode", forKey: "verificationMode")

        #expect(AppSettings(store: store).verificationMode == .source)
    }

    @MainActor
    @Test func createASCMHLForcesSourceAndDestinationAndOtherModesDisableIt() {
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)

        settings.createASCMHL = true
        #expect(settings.verificationMode == .sourceAndDestination)
        #expect(settings.createASCMHL)

        settings.verificationMode = .transfer
        #expect(!settings.createASCMHL)
        settings.createASCMHL = true
        settings.verificationMode = .source
        #expect(!settings.createASCMHL)
        #expect(settings.verificationMode == .source)
    }

    @MainActor
    @Test func invalidPersistedASCMHLModeCombinationLoadsDisabled() {
        let store = InMemorySettingsStore()
        store.set(true, forKey: "createASCMHL")
        store.set(VerificationMode.source.rawValue, forKey: "verificationMode")

        let settings = AppSettings(store: store)

        #expect(settings.verificationMode == .source)
        #expect(!settings.createASCMHL)
        #expect(store.object(forKey: "createASCMHL") as? Bool == false)
    }
}
