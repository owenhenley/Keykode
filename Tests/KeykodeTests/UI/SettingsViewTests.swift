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

        #expect(menuBarRow < collapseRow)
        #expect(!settings.showMenuBarIcon)
        #expect(!settings.collapseFolderStructure)

        try inspection.find(viewWithAccessibilityIdentifier: "menuBarToggle").toggle().tap()
        #expect(settings.showMenuBarIcon)

        try inspection.find(viewWithAccessibilityIdentifier: "collapseToggle").toggle().tap()
        #expect(settings.collapseFolderStructure)
    }

    @Test func verificationOptionsAreGroupedOrderedSelectableAndKeepASCMLHCoupling() throws {
        let context = AppSettingsTestContext()
        defer { context.cleanUp() }
        let settings = context.settings
        let inspection = try SettingsView(settings: settings).inspect()
        let texts = try inspection.findAll(ViewType.Text.self).map { try $0.string() }
        let menuBarRow = try #require(texts.firstIndex(of: "Show menu bar icon"))
        let collapseRow = try #require(texts.firstIndex(of: "Collapse folder structure"))
        let verificationHeader = try #require(texts.firstIndex(of: "Verification"))
        let transferRow = try #require(texts.firstIndex(of: "Transfer"))
        let sourceRow = try #require(texts.firstIndex(of: "Source"))
        let sourceAndDestinationRow = try #require(texts.firstIndex(of: "Source & Destination"))
        let ascMHLRow = try #require(texts.firstIndex(of: "Create ASC MHL"))
        let ignoredExtensionsHeader = try #require(texts.firstIndex(of: "Ignored file extensions"))

        let sectionTitles = Set([
            "Show menu bar icon",
            "Collapse folder structure",
            "Create ASC MHL",
            "Ignored file extensions",
            "Verification",
        ])
        #expect(texts.filter { sectionTitles.contains($0) } == [
            "Show menu bar icon",
            "Collapse folder structure",
            "Create ASC MHL",
            "Ignored file extensions",
            "Verification",
        ])
        #expect(menuBarRow < collapseRow)
        #expect(collapseRow < ascMHLRow)
        #expect(ascMHLRow < ignoredExtensionsHeader)
        #expect(ignoredExtensionsHeader < verificationHeader)
        #expect(verificationHeader < transferRow)
        #expect(transferRow < sourceRow)
        #expect(sourceRow < sourceAndDestinationRow)

        let signatureName = try #require(texts.firstIndex(of: "Keykode"))
        let signatureVersion = try #require(texts.firstIndex(of: "Version \(AppInfo.version)"))
        #expect(sourceAndDestinationRow < signatureName)
        #expect(signatureName < signatureVersion)
        let signature = try inspection.find(viewWithAccessibilityIdentifier: "appSignature")
        #expect(
            try signature.findAll(ViewType.Text.self).map { try $0.string() } ==
                ["Keykode", "Version \(AppInfo.version)"]
        )

        #expect(settings.verificationMode == .source)
        #expect(!settings.createASCMHL)

        let modeIDs = VerificationMode.allCases.map { "verificationMode.\($0.rawValue)" }
        let initialValues = try modeIDs.map {
            try inspection.find(viewWithAccessibilityIdentifier: $0).accessibilityValue().string()
        }
        #expect(initialValues == ["Not selected", "Selected", "Not selected"])
        #expect(initialValues.filter { $0 == "Selected" }.count == 1)
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "verificationMode.transfer")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "circle"
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "verificationMode.source")
                .find(ViewType.Image.self)
                .actualImage()
                .name() == "largecircle.fill.circle"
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

        let updatedInspection = try SettingsView(settings: settings).inspect()
        try updatedInspection.find(viewWithAccessibilityIdentifier: "ascMHLToggle").toggle().tap()
        #expect(settings.createASCMHL)
        #expect(settings.verificationMode == .sourceAndDestination)

        let enabledInspection = try SettingsView(settings: settings).inspect()
        try enabledInspection.find(viewWithAccessibilityIdentifier: "verificationMode.source")
            .button()
            .tap()
        #expect(settings.verificationMode == .source)
        #expect(!settings.createASCMHL)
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
        let extensionTexts = try updatedInspection.findAll(ViewType.Text.self)
            .map { try $0.string() }
            .filter { $0.hasPrefix(".") }
        #expect(extensionTexts.contains(".mp3"))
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
private func matchingViews(
    id: String,
    in inspection: InspectableView<ViewType.ClassifiedView>
) -> [InspectableView<ViewType.ClassifiedView>] {
    inspection.findAll { (try? $0.accessibilityIdentifier()) == id }
}
