import Foundation
import Testing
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

    @Test func missingURLsAreIgnored() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let missing = temporaryDirectory.url.appendingPathComponent("missing")

        #expect(DriveDropHandler.drives(from: [missing], directoriesOnly: false).isEmpty)
    }

    @Test func loadFirstReturnsDriveFromURLObject() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("clip.mov")
        try Data("clip".utf8).write(to: source)
        let provider = NSItemProvider(object: source as NSURL)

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

    @Test func loadFirstRejectsAFileWhenDirectoriesOnly() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let file = temporaryDirectory.url.appendingPathComponent("clip.mov")
        try Data("clip".utf8).write(to: file)
        let provider = NSItemProvider(object: file as NSURL)

        let drives = await withCheckedContinuation { (continuation: CheckedContinuation<[DriveInfo], Never>) in
            let didAccept = DriveDropHandler.loadFirst(
                [provider],
                directoriesOnly: true,
                onComplete: { continuation.resume(returning: $0) }
            )
            #expect(didAccept)
        }

        #expect(drives.isEmpty)
    }

    @Test func loadAllPreservesProviderOrder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let first = temporaryDirectory.url.appendingPathComponent("first", isDirectory: true)
        let file = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let second = temporaryDirectory.url.appendingPathComponent("second", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try Data("clip".utf8).write(to: file)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)

        let providers = [
            NSItemProvider(object: second as NSURL),
            NSItemProvider(object: file as NSURL),
            NSItemProvider(object: first as NSURL),
        ]

        let paths = await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            let didAccept = DriveDropHandler.loadAll(
                providers,
                directoriesOnly: false,
                onComplete: { drives in continuation.resume(returning: drives.map(\.path)) }
            )
            #expect(didAccept)
        }

        #expect(paths == [second.path, file.path, first.path])
    }

    @Test func emptyProviderListsReturnFalse() {
        let loadFirstAccepted = DriveDropHandler.loadFirst(
            [],
            directoriesOnly: false,
            onComplete: { _ in Issue.record("An empty provider list must not complete.") }
        )
        let loadAllAccepted = DriveDropHandler.loadAll(
            [],
            directoriesOnly: false,
            onComplete: { _ in Issue.record("An empty provider list must not complete.") }
        )

        #expect(!loadFirstAccepted)
        #expect(!loadAllAccepted)
    }
}
