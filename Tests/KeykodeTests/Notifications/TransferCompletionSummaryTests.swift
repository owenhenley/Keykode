import Testing
@testable import Keykode

@Suite
struct TransferCompletionSummaryTests {
    @Test func completedSummaryFormatsFileCountAndDriveNames() {
        let summary = TransferCompletionSummary(
            outcome: .completed,
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 2,
            byteCount: 2_000_000
        )

        #expect(summary.notificationTitle == "Transfer Complete")
        #expect(summary.notificationBody.hasPrefix("2 files"))
        #expect(summary.notificationBody.contains("Card"))
        #expect(summary.notificationBody.contains("Backup"))
        #expect(summary.notificationBody.hasSuffix("."))
    }

    @Test func completedSummaryUsesSingularFileAndJoinsMultipleNames() {
        let summary = TransferCompletionSummary(
            outcome: .completed,
            sourceNames: ["Card A", "Card B", "Card C"],
            destinationNames: ["Backup 1", "Backup 2"],
            fileCount: 1,
            byteCount: 0
        )

        #expect(summary.notificationBody.hasPrefix("1 file copied"))
        #expect(!summary.notificationBody.contains("1 files"))
        #expect(summary.notificationBody.contains("Card A, Card B, and Card C"))
        #expect(summary.notificationBody.contains("Backup 1 and Backup 2"))
    }

    @Test func failedSummaryUsesTheErrorMessage() {
        let summary = TransferCompletionSummary(
            outcome: .failed("The disk is full"),
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 1,
            byteCount: 100
        )

        #expect(summary.notificationTitle == "Transfer Failed")
        #expect(summary.notificationBody == "The disk is full")
    }

    @Test func cancelledSummaryMentionsTheDrives() {
        let summary = TransferCompletionSummary(
            outcome: .cancelled(manually: false),
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 1,
            byteCount: 100
        )

        #expect(summary.notificationTitle == "Transfer Cancelled")
        #expect(summary.notificationBody.contains("Card"))
        #expect(summary.notificationBody.contains("Backup"))
        #expect(summary.shouldSendNotification)
    }

    @Test func manualCancellationDoesNotSendANotification() {
        let summary = TransferCompletionSummary(
            outcome: .cancelled(manually: true),
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 1,
            byteCount: 100
        )

        #expect(!summary.shouldSendNotification)
    }
}
