import SwiftUI

struct ErrorModal: View {
    let message: String
    @Binding var isPresented: Bool
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.black.opacity(reduceTransparency ? 0.6 : AppChromeColors.modalDimOpacity)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }

            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.red)

                Text("Transfer Error")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)

                Text(message)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: {
                    isPresented = false
                }) {
                    Text("OK")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(white: 0.11))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.kodakYellow)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("errorOKButton")
            }
            .padding(24)
            .frame(width: 320)
            .background {
                if reduceTransparency {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(AppChromeColors.modalOpaque)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                } else {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(AppChromeColors.modalGlassTint)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                }
            }
        }
    }
}
