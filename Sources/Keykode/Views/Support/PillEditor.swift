import SwiftUI

struct PillEditor: View {
    let items: [String]
    let displayText: (String) -> String
    let removeAccessibilityLabel: (String) -> String
    let onRemove: (String) -> Void
    @Binding var newItem: String
    let placeholder: String
    let fieldWidth: CGFloat
    let onSubmit: () -> Void
    let fieldIdentifier: String
    let addButtonIdentifier: String
    let removeButtonIdentifier: String
    let addAccessibilityLabel: String
    var isEnabled = true

    var body: some View {
        PillFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 4) {
                    Text(displayText(item))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Button(action: { onRemove(item) }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(!isEnabled)
                    .accessibilityIdentifier(removeButtonIdentifier)
                    .accessibilityLabel(removeAccessibilityLabel(item))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 4) {
                TextField(placeholder, text: $newItem)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.white)
                    .tint(.kodakYellow)
                    .frame(width: fieldWidth)
                    .onSubmit(onSubmit)
                    .disabled(!isEnabled)
                    .accessibilityIdentifier(fieldIdentifier)
                Button(action: onSubmit) {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(
                            newItem.isEmpty || !isEnabled ? .white.opacity(0.3) : .kodakYellow
                        )
                }
                .buttonStyle(.plain)
                .disabled(newItem.isEmpty || !isEnabled)
                .accessibilityIdentifier(addButtonIdentifier)
                .accessibilityLabel(addAccessibilityLabel)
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
            .fixedSize(horizontal: true, vertical: false)
        }
        .opacity(isEnabled ? 1 : 0.4)
    }
}
