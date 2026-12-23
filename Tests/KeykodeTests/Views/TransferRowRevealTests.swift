import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct TransferRowRevealTests {
    @Test func folderSourcesRevealTheirDestinationFolderWhenItExists() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        let destinationSourceURL = destinationURL.appendingPathComponent("Source", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationSourceURL, withIntermediateDirectories: true)

        let source = try requireDriveInfo(at: sourceURL)
        let destination = try requireDriveInfo(at: destinationURL)

        #expect(TransferRow.revealURL(source: source, destination: destination) == destinationSourceURL)
    }

    @Test func rowFallsBackToDestinationRootForFilesOrMissingFolders() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceFolder = temporaryDirectory.url.appendingPathComponent("Missing", isDirectory: true)
        let sourceFileURL = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        try Data("clip".utf8).write(to: sourceFileURL)
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        let destination = try requireDriveInfo(at: destinationURL)
        let folderSource = DriveInfo(
            name: sourceFolder.lastPathComponent,
            path: sourceFolder.path,
            size: 0,
            url: sourceFolder
        )
        let fileSource = try requireDriveInfo(at: sourceFileURL)

        #expect(TransferRow.revealURL(source: folderSource, destination: destination) == destinationURL)
        #expect(TransferRow.revealURL(source: fileSource, destination: destination) == destinationURL)
    }

    @Test func rowInvokesInjectedRevealHandlerWithTheResolvedURL() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("Source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("Destination", isDirectory: true)
        let destinationSourceURL = destinationURL.appendingPathComponent("Source", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationSourceURL, withIntermediateDirectories: true)

        var revealedURL: URL?
        let row = TransferRow(
            source: try requireDriveInfo(at: sourceURL),
            destination: try requireDriveInfo(at: destinationURL),
            progress: nil,
            reveal: { revealedURL = $0 }
        )

        row.revealInFinder()

        #expect(revealedURL == destinationSourceURL)
    }
}
