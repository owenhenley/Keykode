import SwiftUI

struct TransferProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let transferProgress: Double
    let verificationProgress: Double
    let state: TransferState
    let showState: Bool

    init(
        transferProgress: Double,
        verificationProgress: Double,
        state: TransferState,
        showState: Bool = true
    ) {
        self.transferProgress = transferProgress
        self.verificationProgress = verificationProgress
        self.state = state
        self.showState = showState
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Background
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.1))

                // Transfer progress (Kodak yellow)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.kodakYellow)
                    .frame(width: geometry.size.width * clampedTransferProgress)
                    .animation(
                        reduceMotion ? nil : .linear(duration: 0.08),
                        value: clampedTransferProgress
                    )

                // Verification progress (green overlay)
                if clampedVerificationProgress > 0 {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.verificationGreen)
                        .frame(width: geometry.size.width * clampedVerificationProgress)
                        .animation(
                            reduceMotion ? nil : .linear(duration: 0.08),
                            value: clampedVerificationProgress
                        )
                }

                if showState {
                    HStack {
                        Spacer()
                        Text(stateText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.white.opacity(0.2))
                            )
                        Spacer()
                    }
                }
            }
        }
        .frame(height: 8)
    }

    var clampedTransferProgress: Double {
        min(max(transferProgress, 0), 1)
    }

    var clampedVerificationProgress: Double {
        min(max(verificationProgress, 0), 1)
    }

    private var stateText: String {
        switch state {
        case .transferring:
            return "Transferring"
        case .verifying:
            return "Verifying"
        case .completed:
            return "Complete"
        case .failed:
            return "Failed"
        case .cancelled:
            return "Cancelled"
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        TransferProgressBar(
            transferProgress: 0.5,
            verificationProgress: 0.0,
            state: .transferring
        )
        .frame(width: 300)
        .padding()

        TransferProgressBar(
            transferProgress: 0.8,
            verificationProgress: 0.3,
            state: .verifying
        )
        .frame(width: 300)
        .padding()

        TransferProgressBar(
            transferProgress: 1.0,
            verificationProgress: 1.0,
            state: .completed
        )
        .frame(width: 300)
        .padding()
    }
    .background(Color.black)
}
