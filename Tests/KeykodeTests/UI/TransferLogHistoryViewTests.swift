import Foundation
import SwiftUI
import Testing
import ViewInspector
@testable import Keykode

@Suite
@MainActor
struct TransferLogHistoryViewTests {
    @Test func emptyHistoryShowsEmptyStateAndDisablesReveal() throws {
        let view = TransferLogHistoryView(store: FakeTransferLogHistoryStore(entries: []))
        let inspection = try view.inspect()

        #expect(try inspection.find(text: "No transfer logs yet").string() == "No transfer logs yet")
        #expect(try inspection.find(text: "Transfer Log History").string() == "Transfer Log History")
        let emptyState = try inspection.find(
            viewWithAccessibilityIdentifier: "transferLogHistoryEmptyState"
        )
        #expect(
            try emptyState.find(text: "Checksum reports will appear here after a transfer.").string()
                == "Checksum reports will appear here after a transfer."
        )
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "transferLogHistoryRevealButton")
                .button()
                .isDisabled()
        )
    }

    @Test func populatedHistoryShowsEntriesAndSelectedLogDetail() throws {
        let first = makeEntry(
            fileName: "Keykode_Card_1_success.log",
            sourcePath: "/Volumes/Card",
            destinationPath: "/Volumes/Backup",
            contents: "First report contents"
        )
        let second = makeEntry(
            fileName: "Keykode_Card_2_failure.log",
            sourcePath: "/Volumes/Card Two",
            destinationPath: "/Volumes/Backup Two",
            contents: "Second report contents"
        )
        var revealedURL: URL?
        let view = TransferLogHistoryView(
            store: FakeTransferLogHistoryStore(entries: [first, second]),
            revealInFinder: { revealedURL = $0 }
        )
        let inspection = try view.inspect()

        #expect(try inspection.find(text: "Card → Backup").string() == "Card → Backup")
        #expect(try inspection.find(text: "Card Two → Backup Two").string() == "Card Two → Backup Two")
        #expect(try inspection.findAll(ViewType.Text.self).map { try $0.string() }.contains(first.contents))
        #expect(
            try inspection.find(viewWithAccessibilityIdentifier: "transferLogHistoryRow.\(second.fileName)")
                .button()
                .isDisabled() == false
        )

        try inspection.find(viewWithAccessibilityIdentifier: "transferLogHistoryRevealButton")
            .button()
            .tap()
        #expect(revealedURL == first.fileURL)
    }

    private func makeEntry(
        fileName: String,
        sourcePath: String,
        destinationPath: String,
        contents: String
    ) -> TransferLogEntry {
        TransferLogEntry(
            fileName: fileName,
            fileURL: URL(fileURLWithPath: "/tmp/\(fileName)"),
            result: .success,
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_000_005),
            filesVerified: 2,
            totalFiles: 2,
            contents: contents
        )
    }
}

private final class FakeTransferLogHistoryStore: TransferLogHistoryStoring {
    let entries: [TransferLogEntry]

    init(entries: [TransferLogEntry]) {
        self.entries = entries
    }

    func record(contents: String, originalFileName: String) {}

    func loadEntries() -> [TransferLogEntry] {
        entries
    }
}
