import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Keykode

@Suite
@MainActor
struct DriveDropHandlerTests {
    @Test func sourceURLsKeepProviderOrderAllowFilesAndPreserveDuplicates() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let firstDirectory = temporaryDirectory.url.appendingPathComponent("first", isDirectory: true)
        let file = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let lastDirectory = temporaryDirectory.url.appendingPathComponent("last", isDirectory: true)
        try FileManager.default.createDirectory(at: firstDirectory, withIntermediateDirectories: true)
        try Data("clip".utf8).write(to: file)
        try FileManager.default.createDirectory(at: lastDirectory, withIntermediateDirectories: true)

        let drives = DriveDropHandler.drives(
            from: [file, firstDirectory, file, lastDirectory],
            directoriesOnly: false
        )

        #expect(drives.map(\.path) == [file.path, firstDirectory.path, file.path, lastDirectory.path])
        #expect(drives.map(\.isDirectory) == [false, true, false, true])
    }

    @Test func destinationURLsFilterFilesWithoutReorderingDirectories() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let firstDirectory = temporaryDirectory.url.appendingPathComponent("first", isDirectory: true)
        let file = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let secondDirectory = temporaryDirectory.url.appendingPathComponent("second", isDirectory: true)
        try FileManager.default.createDirectory(at: firstDirectory, withIntermediateDirectories: true)
        try Data("clip".utf8).write(to: file)
        try FileManager.default.createDirectory(at: secondDirectory, withIntermediateDirectories: true)

        let drives = DriveDropHandler.drives(
            from: [secondDirectory, file, firstDirectory, secondDirectory],
            directoriesOnly: true
        )

        #expect(drives.map(\.path) == [secondDirectory.path, firstDirectory.path, secondDirectory.path])
        #expect(drives.map(\.isDirectory) == [true, true, true])
    }

    @Test func malformedItemsAndMissingURLsAreIgnored() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let missing = temporaryDirectory.url.appendingPathComponent("missing")

        #expect(DriveDropHandler.fileURL(from: "not file data") == nil)
        #expect(DriveDropHandler.drives(from: [missing], directoriesOnly: false).isEmpty)
    }

    @Test func loadFirstConvertsAProviderAndRejectsAnEmptyList() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("clip.mov")
        try Data("clip".utf8).write(to: source)
        let provider = fileURLProvider(source)
        let rejectedEmptyList = DriveDropHandler.loadFirst(
            [],
            directoriesOnly: false,
            onComplete: { _ in Issue.record("An empty provider list must not complete.") }
        )
        #expect(!rejectedEmptyList)

        let paths = await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            let didAccept = DriveDropHandler.loadFirst(
                [provider],
                directoriesOnly: false,
                onComplete: { drives in continuation.resume(returning: drives.map(\.path)) }
            )
            #expect(didAccept)
        }

        #expect(paths == [source.path])
    }

    @Test func loadAllReturnsFilteredDrivesInProviderOrder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let first = temporaryDirectory.url.appendingPathComponent("first", isDirectory: true)
        let file = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let second = temporaryDirectory.url.appendingPathComponent("second", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try Data("clip".utf8).write(to: file)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)

        let providers = [fileURLProvider(second), fileURLProvider(file), fileURLProvider(first)]
        let rejectedEmptyList = DriveDropHandler.loadAll(
            [],
            directoriesOnly: true,
            onComplete: { _ in Issue.record("An empty provider list must not complete.") }
        )
        #expect(!rejectedEmptyList)

        let paths = await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            let didAccept = DriveDropHandler.loadAll(
                providers,
                directoriesOnly: true,
                onComplete: { drives in continuation.resume(returning: drives.map(\.path)) }
            )
            #expect(didAccept)
        }

        #expect(paths == [second.path, first.path])
    }

    private func fileURLProvider(_ url: URL) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.fileURL.identifier,
            visibility: .all
        ) { completion in
            completion(url.dataRepresentation, nil)
            return nil
        }
        return provider
    }
}
