import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let appVersion: String
    @State private var localNewExtension: String
    @Binding private var newExtension: String
    @Environment(\.dismiss) private var dismiss

    init(
        settings: AppSettings = .shared,
        extensionInput: Binding<String>? = nil,
        appVersion: String = AppInfo.version
    ) {
        _settings = ObservedObject(wrappedValue: settings)
        self.appVersion = appVersion
        let localInput = State(initialValue: "")
        _localNewExtension = localInput
        _newExtension = extensionInput ?? localInput.projectedValue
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

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Collapse folder structure")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Copy video files only, into one folder per destination")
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

                    SettingsDivider()

                    SettingsRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Create ASC MHL")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Seals each copied folder with an ASC Media Hash List (requires Source & Destination verification)")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.createASCMHL)
                            .toggleStyle(.switch)
                            .tint(.kodakYellow)
                            .labelsHidden()
                            .accessibilityIdentifier("ascMHLToggle")
                    }

                    SettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ignored file extensions")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Files with these extensions are skipped during transfer")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 72), spacing: 8, alignment: .leading)],
                            alignment: .leading,
                            spacing: 8
                        ) {
                            ForEach(settings.ignoredExtensions.sorted(), id: \.self) { ext in
                                HStack(spacing: 4) {
                                    Text(".\(ext)")
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.85))
                                    Button(action: {
                                        settings.removeExtension(ext)
                                    }) {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundColor(.white.opacity(0.5))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("removeExtensionButton")
                                    .accessibilityLabel("Remove .\(ext)")
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                                .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
                                .frame(alignment: .leading)
                            }

                            HStack(spacing: 4) {
                                TextField("Add…", text: $newExtension)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(.white)
                                    .frame(width: 60)
                                    .onSubmit(addExtension)
                                    .accessibilityIdentifier("extensionField")
                                Button(action: addExtension) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(newExtension.isEmpty ? .white.opacity(0.3) : .blue)
                                }
                                .buttonStyle(.plain)
                                .disabled(newExtension.isEmpty)
                                .accessibilityIdentifier("addExtensionButton")
                                .accessibilityLabel("Add extension")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(
                                Capsule().stroke(
                                    Color.white.opacity(0.25),
                                    style: StrokeStyle(lineWidth: 1, dash: [3])
                                )
                            )
                            .frame(alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    SettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Verification")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                            Text("Choose one — from fastest to most thorough")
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
                    Text("Version \(appVersion)")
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
        .background(Color(white: 0.12))
    }

    private func addExtension() {
        guard !newExtension.isEmpty else { return }
        settings.addExtension(newExtension)
        newExtension = ""
    }

    private func verificationOption(_ mode: VerificationMode) -> some View {
        let isSelected = settings.verificationMode == mode
        return Button {
            settings.verificationMode = mode
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 16))
                    .foregroundColor(isSelected ? .kodakYellow : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                    Text(mode.detail)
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
        .accessibilityIdentifier("verificationMode.\(mode.rawValue)")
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
