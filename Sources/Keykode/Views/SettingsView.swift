import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let appVersion: String
    let appBuild: String
    let sourceCount: Int
    @State private var localNewExtension = ""
    @State private var localNewDiskPattern = ""
    @State private var showingLogHistory = false
    private let externalNewExtension: Binding<String>?
    private let externalNewDiskPattern: Binding<String>?
    private let logHistoryStore: any TransferLogHistoryStoring
    @Environment(\.dismiss) private var dismiss
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency

    init(
        settings: AppSettings = .shared,
        extensionInput: Binding<String>? = nil,
        diskPatternInput: Binding<String>? = nil,
        sourceCount: Int = 1,
        appVersion: String = AppInfo.version,
        appBuild: String = AppInfo.build,
        logHistoryStore: any TransferLogHistoryStoring = TransferLogHistoryStore()
    ) {
        _settings = ObservedObject(wrappedValue: settings)
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.sourceCount = sourceCount
        self.logHistoryStore = logHistoryStore
        externalNewExtension = extensionInput
        externalNewDiskPattern = diskPatternInput
    }

    private var newExtension: Binding<String> {
        externalNewExtension ?? $localNewExtension
    }

    private var newDiskPattern: Binding<String> {
        externalNewDiskPattern ?? $localNewDiskPattern
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Settings")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .padding(.top, 20)
                .padding(.bottom, 16)

            ScrollView {
                VStack(spacing: 0) {
                    SubtleScrollIndicators()
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto-set a Disk as a Source")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Disk names to match; * matches any text")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Toggle("", isOn: $settings.autoSetSourceFromDiskName)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("autoSourceToggle")
                    }

                    PillEditor(
                        items: settings.autoSourceDiskNamePatterns.sorted(),
                        displayText: { $0 },
                        removeAccessibilityLabel: { "Remove \($0)" },
                        onRemove: { settings.removeAutoSourceDiskPattern($0) },
                        newItem: newDiskPattern,
                        placeholder: "Add…",
                        fieldWidth: 54,
                        onSubmit: addDiskPattern,
                        fieldIdentifier: "diskPatternField",
                        addButtonIdentifier: "addDiskPatternButton",
                        removeButtonIdentifier: "removeDiskPatternButton",
                        addAccessibilityLabel: "Add disk name",
                        isEnabled: settings.autoSetSourceFromDiskName
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Eject source when transfer completed")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Eject the source disk after a successful transfer")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Toggle("", isOn: $settings.ejectSourceWhenTransferCompleted)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("ejectSourceToggle")
                    }

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Collapse folder structure")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Copy video files only, without subfolders")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Toggle("", isOn: $settings.collapseFolderStructure)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("collapseToggle")
                    }

                    VStack(spacing: 0) {
                        ForEach(CollapsedFolderLocation.allCases.indices, id: \.self) { index in
                            collapsedFolderOption(CollapsedFolderLocation.allCases[index])
                            if index < CollapsedFolderLocation.allCases.count - 1 {
                                Divider()
                                    .overlay(Color.white.opacity(0.06))
                                    .padding(.leading, 40)
                            }
                        }
                    }
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.white.opacity(0.03))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                            )
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Collapsed folder")

                    SettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ignored file extensions")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.white)
                                Text("Files with these extensions are skipped during transfer")
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.5))
                            }
                            Spacer()
                            Toggle("", isOn: $settings.ignoredExtensionsEnabled)
                                .toggleStyle(.switch)
                                .tint(.kodakYellow)
                                .labelsHidden()
                                .accessibilityIdentifier("ignoredExtensionsToggle")
                        }

                        PillEditor(
                            items: settings.ignoredExtensions.sorted(),
                            displayText: { ".\($0)" },
                            removeAccessibilityLabel: { "Remove .\($0)" },
                            onRemove: { settings.removeExtension($0) },
                            newItem: newExtension,
                            placeholder: "Add…",
                            fieldWidth: 34,
                            onSubmit: addExtension,
                            fieldIdentifier: "extensionField",
                            addButtonIdentifier: "addExtensionButton",
                            removeButtonIdentifier: "removeExtensionButton",
                            addAccessibilityLabel: "Add extension",
                            isEnabled: settings.ignoredExtensionsEnabled
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    SettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Verification")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Choose how copied files are verified")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }

                        VStack(spacing: 0) {
                            ForEach(VerificationMode.allCases.indices, id: \.self) { index in
                                verificationOption(VerificationMode.allCases[index])
                                if index < VerificationMode.allCases.count - 1 {
                                    Divider()
                                        .overlay(Color.white.opacity(0.06))
                                        .padding(.leading, 40)
                                }
                            }
                        }
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.white.opacity(0.03))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Verification")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Write transfer log to destination")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Save a checksum .log beside the files; history is always kept")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Toggle("", isOn: $settings.writeTransferLogToDestination)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("writeTransferLogToggle")
                    }

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Transfer log history")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Review checksum reports saved from previous transfers")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Button("View History…") {
                            showingLogHistory = true
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                        .accessibilityIdentifier("transferLogHistoryButton")
                    }

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show menu bar icon")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Shows transfer progress in the menu bar")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                        Toggle("", isOn: $settings.showMenuBarIcon)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("menuBarToggle")
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
                .padding(.horizontal, 24)

                VStack(spacing: 2) {
                    Text(AppInfo.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))
                    Text("Version \(appVersion) (Build \(appBuild))")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.4))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .accessibilityIdentifier("appSignature")
            }

            Button(action: {
                dismiss()
            }) {
                Text("Close")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(white: 0.11))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.kodakYellow)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .padding(24)
        }
        .background(AppChromeColors.content(reduceTransparency: reduceTransparency))
        .translucentWindowBackground(opaque: AppChromeColors.contentOpaque)
        .sheet(isPresented: $showingLogHistory) {
            TransferLogHistoryView(store: logHistoryStore)
        }
    }

    private func addExtension() {
        guard !newExtension.wrappedValue.isEmpty else { return }
        settings.addExtension(newExtension.wrappedValue)
        newExtension.wrappedValue = ""
    }

    private func addDiskPattern() {
        guard !newDiskPattern.wrappedValue.isEmpty else { return }
        settings.addAutoSourceDiskPattern(newDiskPattern.wrappedValue)
        newDiskPattern.wrappedValue = ""
    }

    private func verificationOption(_ mode: VerificationMode) -> some View {
        optionRow(
            title: mode.title,
            detail: mode.detail,
            isSelected: settings.verificationMode == mode,
            identifier: "verificationMode.\(mode.rawValue)"
        ) {
            settings.verificationMode = mode
        }
    }

    private func collapsedFolderOption(_ location: CollapsedFolderLocation) -> some View {
        let isEnabled = settings.collapseFolderStructure &&
            !(location == .destinationFolder && sourceCount > 1)
        return optionRow(
            title: location.title,
            detail: location.detail,
            isSelected: settings.collapsedFolderLocation == location,
            identifier: "collapsedFolderLocation.\(location.rawValue)",
            isEnabled: isEnabled
        ) {
            settings.collapsedFolderLocation = location
        }
        .opacity(isEnabled ? 1 : 0.4)
    }

    private func optionRow(
        title: String,
        detail: String,
        isSelected: Bool,
        identifier: String,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 16))
                    .foregroundColor(isSelected ? .kodakYellow : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.kodakYellow.opacity(0.12))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(identifier)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}

private struct SettingsRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) {
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .overlay(Color.white.opacity(0.08))
            .padding(.leading, 16)
    }
}
