import SwiftUI
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct TransferProgressBarTests {
    @Test func progressValuesAreClampedToTheBarRange() {
        let view = TransferProgressBar(
            transferProgress: 1.4,
            verificationProgress: -0.2,
            state: .transferring
        )

        #expect(view.clampedTransferProgress == 1)
        #expect(view.clampedVerificationProgress == 0)
    }

    @Test func progressColorsAndVerificationOverlayReflectTheCurrentValues() throws {
        let view = TransferProgressBar(
            transferProgress: 0.6,
            verificationProgress: 0.25,
            state: .verifying
        )
        .frame(width: 200)
        let inspection = try view.inspect()
        let stack = try inspection.geometryReader().zStack()

        #expect(try stack.shape(0).fillShapeStyle(Color.self) == Color.white.opacity(0.1))
        #expect(try stack.shape(1).fillShapeStyle(Color.self) == Color.kodakYellow)
        #expect(try stack.shape(2).fillShapeStyle(Color.self) == Color.verificationGreen)
        #expect(try inspection.find(text: "Verifying").string() == "Verifying")
    }

    @Test func zeroVerificationHidesGreenOverlayAndShowStateCanBeDisabled() throws {
        let view = TransferProgressBar(
            transferProgress: 0.4,
            verificationProgress: 0,
            state: .failed,
            showState: false
        )
        let inspection = try view.inspect()
        let stack = try inspection.geometryReader().zStack()

        #expect(try stack.shape(0).fillShapeStyle(Color.self) == Color.white.opacity(0.1))
        #expect(try stack.shape(1).fillShapeStyle(Color.self) == Color.kodakYellow)
        #expect((try? stack.shape(2).fillShapeStyle(Color.self)) == nil)
        #expect(inspection.findAll(ViewType.Text.self).isEmpty)
    }

    @Test func stateLabelsCoverEveryTransferState() throws {
        let states: [(TransferState, String)] = [
            (.transferring, "Transferring"),
            (.verifying, "Verifying"),
            (.completed, "Complete"),
            (.failed, "Failed"),
            (.cancelled, "Cancelled"),
        ]

        for (state, label) in states {
            let inspection = try TransferProgressBar(
                transferProgress: 0,
                verificationProgress: 0,
                state: state
            )
            .inspect()
            #expect(try inspection.find(text: label).string() == label)
        }
    }
}
