import AppKit
import SwiftUI
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct SettingsViewTests {
    @Test func menuBarAndCollapseTogglesAreFirstRowsAndUpdateInjectedSettings() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let inspection = try SettingsView(settings: settings).inspect()
        let texts = try inspection.findAll(ViewType.Text.self).map { try $0.string() }
        let menuBarRow = try #require(texts.firstIndex(of: "Show menu bar icon"))
        let collapseRow = try #require(texts.firstIndex(of: "Collapse folder structure"))

        #expect(collapseRow < menuBarRow)
        #expect(settings.showMenuBarIcon)
        #expect(!settings.collapseFolderStructure)
        #expect(try inspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.sourceFolder")
            .button().isDisabled())

        try inspection.find(viewWithAccessibilityIdentifier: "menuBarToggle").toggle().tap()
        #expect(!settings.showMenuBarIcon)

        try inspection.find(viewWithAccessibilityIdentifier: "collapseToggle").toggle().tap()
        #expect(settings.collapseFolderStructure)
        let enabledInspection = try SettingsView(settings: settings).inspect()
        #expect(try !enabledInspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.sourceFolder")
            .button().isDisabled())
        try enabledInspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.destinationFolder")
            .button().tap()
        #expect(settings.collapsedFolderLocation == .destinationFolder)
        #expect(settings.folderLayoutMode == .collapsedToDestination)
    }

    @Test func collapsedFolderOptionsMatchVerificationStyleAndReflectSelection() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        settings.collapseFolderStructure = true

        let inspection = try SettingsView(settings: settings).inspect()
        let modeIDs = CollapsedFolderLocation.allCases.map { "collapsedFolderLocation.\($0.rawValue)" }
        let values = try modeIDs.map {
            try inspection.find(viewWithAccessibilityIdentifier: $0).accessibilityValue().string()
        }
        #expect(values == ["Selected", "Not selected"])
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.sourceFolder")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "largecircle.fill.circle"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.destinationFolder")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "circle"
        )

        try inspection.find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.destinationFolder")
            .button().tap()
        #expect(settings.collapsedFolderLocation == .destinationFolder)
        let updated = try SettingsView(settings: settings).inspect()
        let updatedValues = try modeIDs.map {
            try updated.find(viewWithAccessibilityIdentifier: $0).accessibilityValue().string()
        }
        #expect(updatedValues == ["Not selected", "Selected"])

        settings.collapseFolderStructure = false
        let disabled = try SettingsView(settings: settings).inspect()
        for id in modeIDs {
            #expect(try disabled.find(viewWithAccessibilityIdentifier: id).button().isDisabled())
        }

        settings.collapseFolderStructure = true
        let multipleSources = try SettingsView(settings: settings, sourceCount: 2).inspect()
        #expect(try !multipleSources
            .find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.sourceFolder")
            .button()
            .isDisabled())
        #expect(try multipleSources
            .find(viewWithAccessibilityIdentifier: "collapsedFolderLocation.destinationFolder")
            .button()
            .isDisabled())
    }

    @Test func autoSourceToggleControlsPatternPillsAndPersistsPatterns() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let patternInput = Binding(wrappedValue: "")
        #expect(!settings.autoSetSourceFromDiskName)
        #expect(settings.autoSourceDiskNamePatterns == AutoSourceDiskMatcher.defaultPatterns)

        let initialInspection = try SettingsView(settings: settings, diskPatternInput: patternInput).inspect()
        #expect(try initialInspection
            .find(viewWithAccessibilityIdentifier: "diskPatternField")
            .textField()
            .isDisabled())
        #expect(try initialInspection
            .find(viewWithAccessibilityIdentifier: "addDiskPatternButton")
            .button()
            .isDisabled())
        try initialInspection.find(viewWithAccessibilityIdentifier: "autoSourceToggle").toggle().tap()
        #expect(settings.autoSetSourceFromDiskName)

        let inspection = try SettingsView(settings: settings, diskPatternInput: patternInput).inspect()
        let patternsField = try inspection
            .find(viewWithAccessibilityIdentifier: "diskPatternField")
            .textField()
        #expect(try !patternsField.isDisabled())
        try patternsField.setInput("CARD*")
        let enteredInspection = try SettingsView(settings: settings, diskPatternInput: patternInput).inspect()
        try enteredInspection.find(viewWithAccessibilityIdentifier: "addDiskPatternButton").button().tap()
        #expect(settings.autoSourceDiskNamePatterns.contains("CARD*"))
        #expect(patternInput.wrappedValue.isEmpty)

        try enteredInspection.find(viewWithAccessibilityIdentifier: "autoSourceToggle").toggle().tap()
        #expect(!settings.autoSetSourceFromDiskName)
        let disabledInspection = try SettingsView(settings: settings, diskPatternInput: patternInput).inspect()
        #expect(try disabledInspection
            .find(viewWithAccessibilityIdentifier: "diskPatternField")
            .textField()
            .isDisabled())

        try disabledInspection.find(viewWithAccessibilityIdentifier: "autoSourceToggle").toggle().tap()
        #expect(settings.autoSetSourceFromDiskName)

        let enabledInspection = try SettingsView(settings: settings, diskPatternInput: patternInput).inspect()
        #expect(!settings.ejectSourceWhenTransferCompleted)
        try enabledInspection.find(viewWithAccessibilityIdentifier: "ejectSourceToggle").toggle().tap()
        #expect(settings.ejectSourceWhenTransferCompleted)
        #expect(settings.writeTransferLogToDestination)
        try enabledInspection.find(viewWithAccessibilityIdentifier: "writeTransferLogToggle").toggle().tap()
        #expect(!settings.writeTransferLogToDestination)
        let removeButtons = matchingViews(id: "removeDiskPatternButton", in: enabledInspection)
        let cardButton = try #require(removeButtons.first {
            (try? $0.accessibilityLabel().string()) == "Remove CARD*"
        })
        try cardButton.button().tap()
        #expect(!settings.autoSourceDiskNamePatterns.contains("CARD*"))
    }

    @Test func ignoredExtensionsToggleIsOnByDefaultAndControlsExtensionEditor() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let extensionInput = Binding(wrappedValue: "")
        #expect(settings.ignoredExtensionsEnabled)

        let enabledInspection = try SettingsView(settings: settings, extensionInput: extensionInput).inspect()
        #expect(try !enabledInspection
            .find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .isDisabled())

        try enabledInspection.find(viewWithAccessibilityIdentifier: "ignoredExtensionsToggle").toggle().tap()
        #expect(!settings.ignoredExtensionsEnabled)

        let disabledInspection = try SettingsView(settings: settings, extensionInput: extensionInput).inspect()
        #expect(try disabledInspection
            .find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .isDisabled())
        #expect(try disabledInspection
            .find(viewWithAccessibilityIdentifier: "addExtensionButton")
            .button()
            .isDisabled())
        let removeButtons = matchingViews(id: "removeExtensionButton", in: disabledInspection)
        #expect(!removeButtons.isEmpty)
        for button in removeButtons {
            #expect(try button.button().isDisabled())
        }

        try disabledInspection.find(viewWithAccessibilityIdentifier: "ignoredExtensionsToggle").toggle().tap()
        #expect(settings.ignoredExtensionsEnabled)

        let reenabledInspection = try SettingsView(settings: settings, extensionInput: extensionInput).inspect()
        #expect(try !reenabledInspection
            .find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .isDisabled())
    }

    @Test func verificationOptionsAreGroupedOrderedSelectableAndIndependentOfLegacyASCMHLSettings() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let inspection = try SettingsView(settings: settings).inspect()
        let texts = try inspection.findAll(ViewType.Text.self).map { try $0.string() }
        let menuBarRow = try #require(texts.firstIndex(of: "Show menu bar icon"))
        let autoSourceRow = try #require(
            texts.firstIndex(of: "Auto-set a Disk as a Source")
        )
        let ejectSourceRow = try #require(texts.firstIndex(of: "Eject source when transfer completed"))
        let collapseRow = try #require(texts.firstIndex(of: "Collapse folder structure"))
        let writeLogRow = try #require(texts.firstIndex(of: "Write transfer log to destination"))
        let historyRow = try #require(texts.firstIndex(of: "Transfer log history"))
        let verificationHeader = try #require(texts.firstIndex(of: "Verification"))
        let sourceRow = try #require(texts.firstIndex(of: "Source"))
        let sourceAndDestinationRow = try #require(texts.firstIndex(of: "Source & Destination"))
        for mode in VerificationMode.allCases {
            #expect(mode.detail.contains("XXH64"))
            #expect(texts.contains(mode.detail))
        }
        let ignoredExtensionsHeader = try #require(texts.firstIndex(of: "Ignored file extensions"))
        #expect(!texts.contains("Create ASC MHL"))

        let sectionTitles = Set([
            "Auto-set a Disk as a Source",
            "Eject source when transfer completed",
            "Collapse folder structure",
            "Ignored file extensions",
            "Verification",
            "Write transfer log to destination",
            "Transfer log history",
            "Show menu bar icon",
        ])
        #expect(texts.filter { sectionTitles.contains($0) } == [
            "Auto-set a Disk as a Source",
            "Eject source when transfer completed",
            "Collapse folder structure",
            "Ignored file extensions",
            "Verification",
            "Write transfer log to destination",
            "Transfer log history",
            "Show menu bar icon",
        ])
        #expect(autoSourceRow < ejectSourceRow)
        #expect(ejectSourceRow < collapseRow)
        #expect(collapseRow < ignoredExtensionsHeader)
        #expect(ignoredExtensionsHeader < verificationHeader)
        #expect(verificationHeader < sourceRow)
        #expect(sourceRow < sourceAndDestinationRow)
        #expect(sourceAndDestinationRow < writeLogRow)
        #expect(writeLogRow < historyRow)
        #expect(historyRow < menuBarRow)
        #expect(
            try !inspection.find(viewWithAccessibilityIdentifier: "transferLogHistoryButton")
                .button()
                .isDisabled()
        )

        let signatureName = try #require(texts.firstIndex(of: "Keykode"))
        let versionText = "Version \(AppInfo.version) (Build \(AppInfo.build))"
        let signatureVersion = try #require(texts.firstIndex(of: versionText))
        #expect(menuBarRow < signatureName)
        #expect(signatureName < signatureVersion)
        let signature = try inspection.find(viewWithAccessibilityIdentifier: "appSignature")
        #expect(
            try signature.findAll(ViewType.Text.self).map { try $0.string() } ==
                ["Keykode", versionText]
        )

        #expect(settings.verificationMode == .source)

        let modeIDs = VerificationMode.allCases.map { "verificationMode.\($0.rawValue)" }
        #expect(modeIDs == ["verificationMode.source", "verificationMode.sourceAndDestination"])
        let initialValues = try modeIDs.map {
            try inspection.find(viewWithAccessibilityIdentifier: $0).accessibilityValue().string()
        }
        #expect(initialValues == ["Selected", "Not selected"])
        #expect(initialValues.filter { $0 == "Selected" }.count == 1)
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "verificationMode.source")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "largecircle.fill.circle"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "verificationMode.sourceAndDestination")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "circle"
        )

        for (index, mode) in VerificationMode.allCases.enumerated() {
            let currentInspection = try SettingsView(settings: settings).inspect()
            try currentInspection.find(viewWithAccessibilityIdentifier: modeIDs[index])
                .button()
                .tap()
            #expect(settings.verificationMode == mode)

            let updatedInspection = try SettingsView(settings: settings).inspect()
            let values = try modeIDs.map {
                try updatedInspection.find(viewWithAccessibilityIdentifier: $0)
                    .accessibilityValue()
                    .string()
            }
            #expect(values.filter { $0 == "Selected" }.count == 1)
            #expect(values[index] == "Selected")
        }
    }

    @Test func extensionFieldNormalizesInputAndAddButtonStartsDisabled() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let extensionInput = Binding(wrappedValue: "")
        let view = SettingsView(settings: settings, extensionInput: extensionInput)
        let emptyInspection = try view.inspect()
        let addButton = try emptyInspection.find(viewWithAccessibilityIdentifier: "addExtensionButton").button()

        #expect(addButton.isDisabled())

        try emptyInspection.find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .setInput("  .MP3 ")
        let enteredInspection = try view.inspect()
        let enabledAddButton = try enteredInspection.find(viewWithAccessibilityIdentifier: "addExtensionButton").button()
        #expect(!enabledAddButton.isDisabled())
        try enabledAddButton.tap()

        #expect(settings.ignoredExtensions.contains("mp3"))
        let updatedInspection = try view.inspect()
        #expect(try updatedInspection.find(viewWithAccessibilityIdentifier: "addExtensionButton").button().isDisabled())
        let extensionTexts = try updatedInspection.findAll(ViewType.Text.self)
            .map { try $0.string() }
            .filter { $0.hasPrefix(".") }
        #expect(extensionTexts.contains(".mp3"))

        try updatedInspection.find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .setInput(".mkv")
        let submitInspection = try view.inspect()
        try submitInspection.find(viewWithAccessibilityIdentifier: "extensionField")
            .textField()
            .callOnSubmit()
        #expect(settings.ignoredExtensions.contains("mkv"))
        #expect(try view.inspect().find(viewWithAccessibilityIdentifier: "addExtensionButton").button().isDisabled())
    }

    @Test func settingsScrollIndicatorIsSubtle() async throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let hosting = NSHostingView(
            rootView: SettingsView(settings: context.settings)
                .frame(width: 500, height: 600)
        )
        hosting.frame = NSRect(x: 0, y: 0, width: 500, height: 600)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        defer { window.close() }

        try await Task.sleep(for: .milliseconds(50))

        let scrollView = try #require(
            allSubviews(of: hosting).compactMap { $0 as? NSScrollView }.first
        )
        #expect(scrollView.verticalScroller?.alphaValue == SubtleScrollIndicators.scrollerOpacity)
    }

    @Test func extensionChipsAreSortedAndRemoveButtonRemovesTheSelectedExtension() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        settings.ignoredExtensions = Set(["zip", "mp3", "xml", "lrf"])
        let inspection = try SettingsView(settings: settings).inspect()
        let extensions = try inspection.findAll(ViewType.Text.self)
            .map { try $0.string() }
            .filter { $0.hasPrefix(".") }

        #expect(extensions == [".lrf", ".mp3", ".xml", ".zip"])

        let removeButtons = matchingViews(id: "removeExtensionButton", in: inspection)
        #expect(removeButtons.count == extensions.count)
        let removeLabels = try removeButtons.map { try $0.accessibilityLabel().string() }
        #expect(removeLabels == extensions.map { "Remove \($0)" })
        let imageNames = try inspection.findAll(ViewType.Image.self)
            .map { try $0.actualImage().name() }
        #expect(!imageNames.contains("minus.circle.fill"))

        let mp3Index = try #require(extensions.firstIndex(of: ".mp3"))
        try removeButtons[mp3Index].button().tap()

        #expect(!settings.ignoredExtensions.contains("mp3"))
        #expect(settings.ignoredExtensions.contains("lrf"))
    }
}

@MainActor
private func allSubviews(of view: NSView) -> [NSView] {
    view.subviews.flatMap { [$0] + allSubviews(of: $0) }
}

@MainActor
private func matchingViews(
    id: String,
    in inspection: InspectableView<ViewType.ClassifiedView>
) -> [InspectableView<ViewType.ClassifiedView>] {
    inspection.findAll { (try? $0.accessibilityIdentifier()) == id }
}
