import Foundation
import Testing
@testable import Keykode

private struct UserDefaultsSettingsSnapshot {
    let ignoredExtensions: Set<String>
    let ignoredExtensionsEnabled: Bool
    let showMenuBarIcon: Bool
    let collapseFolderStructure: Bool
    let collapsedFolderLocation: CollapsedFolderLocation
    let autoSetSourceFromDiskName: Bool
    let autoSourceDiskNamePatterns: Set<String>
    let ejectSourceWhenTransferCompleted: Bool
    let writeTransferLogToDestination: Bool
    let verificationMode: VerificationMode
}

@MainActor
private func userDefaultsRoundTrip(suiteName: String) -> UserDefaultsSettingsSnapshot {
    let defaultsA = UserDefaults(suiteName: suiteName)!
    let settingsA = AppSettings(store: defaultsA)
    settingsA.ignoredExtensions = Set(["xml", "mov"])
    settingsA.ignoredExtensionsEnabled = false
    settingsA.showMenuBarIcon = true
    settingsA.collapseFolderStructure = true
    settingsA.collapsedFolderLocation = .destinationFolder
    settingsA.autoSetSourceFromDiskName = false
    settingsA.autoSourceDiskNamePatterns = Set(["CARD*", "TEST"])
    settingsA.ejectSourceWhenTransferCompleted = true
    settingsA.writeTransferLogToDestination = false
    settingsA.verificationMode = .sourceAndDestination
    _ = defaultsA.synchronize()

    let defaultsB = UserDefaults(suiteName: suiteName)!
    let settingsB = AppSettings(store: defaultsB)
    return UserDefaultsSettingsSnapshot(
        ignoredExtensions: settingsB.ignoredExtensions,
        ignoredExtensionsEnabled: settingsB.ignoredExtensionsEnabled,
        showMenuBarIcon: settingsB.showMenuBarIcon,
        collapseFolderStructure: settingsB.collapseFolderStructure,
        collapsedFolderLocation: settingsB.collapsedFolderLocation,
        autoSetSourceFromDiskName: settingsB.autoSetSourceFromDiskName,
        autoSourceDiskNamePatterns: settingsB.autoSourceDiskNamePatterns,
        ejectSourceWhenTransferCompleted: settingsB.ejectSourceWhenTransferCompleted,
        writeTransferLogToDestination: settingsB.writeTransferLogToDestination,
        verificationMode: settingsB.verificationMode
    )
}

@Suite
struct AppSettingsTests {
    @MainActor
    @Test func defaultsWhenUnset() {
        let settings = AppSettings(store: InMemorySettingsStore())

        #expect(settings.ignoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp"]))
        #expect(settings.ignoredExtensionsEnabled)
        #expect(settings.effectiveIgnoredExtensions == settings.ignoredExtensions)
        #expect(settings.showMenuBarIcon)
        #expect(!settings.collapseFolderStructure)
        #expect(settings.collapsedFolderLocation == .sourceFolder)
        #expect(settings.folderLayoutMode == .original)
        #expect(!settings.autoSetSourceFromDiskName)
        #expect(settings.autoSourceDiskNamePatterns == AutoSourceDiskMatcher.defaultPatterns)
        #expect(!settings.ejectSourceWhenTransferCompleted)
        #expect(settings.writeTransferLogToDestination)
        #expect(settings.verificationMode == .source)
    }

    @MainActor
    @Test func legacySemicolonDiskPatternsMigrateToPills() {
        let store = InMemorySettingsStore()
        store.set("CARD*; ARRI UDF", forKey: "autoSourceDiskNamePatterns")

        let settings = AppSettings(store: store)

        #expect(settings.autoSourceDiskNamePatterns == Set(["CARD*", "ARRI UDF"]))
    }

    @MainActor
    @Test func addingAndRemovingDiskPatternsTrimsAndDeduplicates() {
        let settings = AppSettings(store: InMemorySettingsStore())

        settings.addAutoSourceDiskPattern("  CARD*  ")
        settings.addAutoSourceDiskPattern("card*")
        settings.addAutoSourceDiskPattern("   ")
        #expect(settings.autoSourceDiskNamePatterns == AutoSourceDiskMatcher.defaultPatterns.union(["CARD*"]))

        settings.removeAutoSourceDiskPattern("CARD*")
        #expect(!settings.autoSourceDiskNamePatterns.contains("CARD*"))
    }

    @MainActor
    @Test func legacyCollapseOnlyStoreDefaultsToSourceFolderLocation() {
        let store = InMemorySettingsStore()
        store.set(true, forKey: "collapseFolderStructure")

        let settings = AppSettings(store: store)

        #expect(settings.collapseFolderStructure)
        #expect(settings.collapsedFolderLocation == .sourceFolder)
        #expect(settings.folderLayoutMode == .collapsedToSourceFolder)
    }

    @MainActor
    @Test func folderLayoutModeRequiresCollapseToggleAndFollowsLocation() {
        let settings = AppSettings(store: InMemorySettingsStore())

        settings.collapsedFolderLocation = .destinationFolder
        #expect(settings.folderLayoutMode == .original)

        settings.collapseFolderStructure = true
        #expect(settings.folderLayoutMode == .collapsedToDestination)

        settings.collapsedFolderLocation = .sourceFolder
        #expect(settings.folderLayoutMode == .collapsedToSourceFolder)

        settings.collapseFolderStructure = false
        #expect(settings.folderLayoutMode == .original)
    }

    @MainActor
    @Test func menuBarIconDefaultsOnAndPersistsToggleOff() {
        let store = InMemorySettingsStore()
        let settingsA = AppSettings(store: store)
        #expect(settingsA.showMenuBarIcon)

        settingsA.showMenuBarIcon = false
        #expect(store.object(forKey: "showMenuBarIcon") as? Bool == false)

        let settingsB = AppSettings(store: store)
        #expect(!settingsB.showMenuBarIcon)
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

        #expect(settings.ignoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp", "mkv", "mp4"]))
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

        #expect(AppSettings.shouldIgnoreFile(
            URL(fileURLWithPath: "/tmp/report.XML"),
            ignoredExtensions: settings.ignoredExtensions
        ))
        #expect(AppSettings.shouldIgnoreFile(
            URL(fileURLWithPath: "/tmp/archive.part.LrF"),
            ignoredExtensions: settings.ignoredExtensions
        ))
        #expect(!AppSettings.shouldIgnoreFile(
            URL(fileURLWithPath: "/tmp/README"),
            ignoredExtensions: settings.ignoredExtensions
        ))
        #expect(!AppSettings.shouldIgnoreFile(
            URL(fileURLWithPath: "/tmp/video.mp4"),
            ignoredExtensions: settings.ignoredExtensions
        ))
    }

    @MainActor
    @Test func settingsPersistAcrossInstancesUsingTheSameInMemoryStore() {
        let store = InMemorySettingsStore()
        let settingsA = AppSettings(store: store)

        settingsA.addExtension(".mov")
        settingsA.ignoredExtensionsEnabled = false
        settingsA.showMenuBarIcon = true
        settingsA.collapseFolderStructure = true
        settingsA.collapsedFolderLocation = .sourceFolder
        settingsA.autoSetSourceFromDiskName = false
        settingsA.autoSourceDiskNamePatterns = Set(["CARD*", "TEST"])
        settingsA.ejectSourceWhenTransferCompleted = true
        settingsA.writeTransferLogToDestination = false
        settingsA.verificationMode = .sourceAndDestination

        let settingsB = AppSettings(store: store)
        #expect(settingsB.ignoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp", "mov"]))
        #expect(!settingsB.ignoredExtensionsEnabled)
        #expect(settingsB.effectiveIgnoredExtensions.isEmpty)
        #expect(settingsB.showMenuBarIcon)
        #expect(settingsB.collapseFolderStructure)
        #expect(settingsB.collapsedFolderLocation == .sourceFolder)
        #expect(settingsB.folderLayoutMode == .collapsedToSourceFolder)
        #expect(!settingsB.autoSetSourceFromDiskName)
        #expect(settingsB.autoSourceDiskNamePatterns == Set(["CARD*", "TEST"]))
        #expect(settingsB.ejectSourceWhenTransferCompleted)
        #expect(!settingsB.writeTransferLogToDestination)
        #expect(settingsB.verificationMode == .sourceAndDestination)

        settingsA.showMenuBarIcon = false
        settingsA.collapsedFolderLocation = .destinationFolder
        settingsA.collapseFolderStructure = false
        let settingsC = AppSettings(store: store)
        #expect(!settingsC.showMenuBarIcon)
        #expect(!settingsC.collapseFolderStructure)
        #expect(settingsC.collapsedFolderLocation == .destinationFolder)
        #expect(settingsC.folderLayoutMode == .original)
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
        #expect(!settings.ignoredExtensionsEnabled)
        #expect(settings.showMenuBarIcon)
        #expect(settings.collapseFolderStructure)
        #expect(settings.collapsedFolderLocation == .destinationFolder)
        #expect(!settings.autoSetSourceFromDiskName)
        #expect(settings.autoSourceDiskNamePatterns == Set(["CARD*", "TEST"]))
        #expect(settings.ejectSourceWhenTransferCompleted)
        #expect(!settings.writeTransferLogToDestination)
        #expect(settings.verificationMode == .sourceAndDestination)
    }

    @MainActor
    @Test func userDefaultsRegistrationCentralisesDefaults() {
        let suiteName = "KeykodeTests.UserDefaultsDefaults"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(store: defaults)
        #expect(defaults.object(forKey: "ignoredExtensionsEnabled") as? Bool == true)
        #expect(defaults.object(forKey: "showMenuBarIcon") as? Bool == true)
        #expect(defaults.object(forKey: "collapseFolderStructure") as? Bool == false)
        #expect(defaults.object(forKey: "collapsedFolderLocation") as? String == CollapsedFolderLocation.sourceFolder.rawValue)
        #expect(defaults.object(forKey: "autoSetSourceFromDiskNameEnabled") as? Bool == false)
        #expect(defaults.object(forKey: "ejectSourceWhenTransferCompleted") as? Bool == false)
        #expect(defaults.object(forKey: "writeTransferLogToDestination") as? Bool == true)
        #expect(settings.autoSourceDiskNamePatterns == AutoSourceDiskMatcher.defaultPatterns)
        #expect(defaults.object(forKey: "verificationMode") as? String == VerificationMode.source.rawValue)
        #expect(defaults.object(forKey: "createASCMHL") == nil)
        #expect(settings.showMenuBarIcon)
        #expect(!settings.collapseFolderStructure)
        #expect(settings.collapsedFolderLocation == .sourceFolder)

        settings.showMenuBarIcon = false
        settings.collapseFolderStructure = true
        settings.collapsedFolderLocation = .destinationFolder
        #expect(defaults.object(forKey: "showMenuBarIcon") as? Bool == false)
        let reloaded = AppSettings(store: defaults)
        #expect(!reloaded.showMenuBarIcon)
        #expect(reloaded.collapseFolderStructure)
        #expect(reloaded.collapsedFolderLocation == .destinationFolder)
        #expect(reloaded.folderLayoutMode == .collapsedToDestination)
    }

    @MainActor
    @Test func ignoredExtensionsToggleControlsEffectiveSetAndPersists() {
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)

        #expect(settings.ignoredExtensionsEnabled)
        #expect(settings.effectiveIgnoredExtensions == settings.ignoredExtensions)

        settings.ignoredExtensionsEnabled = false
        #expect(store.object(forKey: "ignoredExtensionsEnabled") as? Bool == false)
        #expect(settings.effectiveIgnoredExtensions.isEmpty)
        #expect(settings.ignoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp"]))

        let reloaded = AppSettings(store: store)
        #expect(!reloaded.ignoredExtensionsEnabled)
        #expect(reloaded.effectiveIgnoredExtensions.isEmpty)

        reloaded.ignoredExtensionsEnabled = true
        #expect(AppSettings(store: store).effectiveIgnoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp"]))
    }

    @MainActor
    @Test func corruptIgnoredExtensionsFallBackToDefaults() {
        let store = InMemorySettingsStore()
        store.set(Data([0xFF, 0x00, 0xA5]), forKey: "ignoredExtensions")

        let settings = AppSettings(store: store)

        #expect(settings.ignoredExtensions == Set(["lrf", "lrv", "thm", "xml", "xmp"]))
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
    @Test func unknownOrRemovedVerificationModeFallsBackToSource() {
        let store = InMemorySettingsStore()

        for rawValue in ["unrecognized-mode", "transfer"] {
            store.set(rawValue, forKey: "verificationMode")
            #expect(AppSettings(store: store).verificationMode == .source)
        }
    }

    @MainActor
    @Test func legacyPersistedASCMHLSettingIsIgnored() {
        let store = InMemorySettingsStore()
        store.set(true, forKey: "createASCMHL")
        store.set(VerificationMode.source.rawValue, forKey: "verificationMode")

        let settings = AppSettings(store: store)

        #expect(settings.verificationMode == .source)
        settings.verificationMode = .sourceAndDestination
        #expect(store.object(forKey: "verificationMode") as? String == VerificationMode.sourceAndDestination.rawValue)
    }
}
