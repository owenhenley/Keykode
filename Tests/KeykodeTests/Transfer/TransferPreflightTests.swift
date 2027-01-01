import Foundation
import Testing
@testable import Keykode

@Suite
struct TransferPreflightTests {
    @Test func missingSourceUsesExistingAccessibilityMessage() {
        let source = makeDriveInfo(at: URL(fileURLWithPath: "/missing/source"))

        do {
            try TransferPreflight().validate(source: source, destinations: [])
            Issue.record("Expected missing source validation to fail.")
        } catch {
            #expect(error.localizedDescription == "Source is not accessible: /missing/source")
        }
    }

    @Test func missingDestinationUsesExistingAccessibilityMessage() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        let source = try requireDriveInfo(at: sourceURL)
        let destination = makeDriveInfo(at: temporaryDirectory.url.appendingPathComponent("missing-destination"))

        do {
            try TransferPreflight().validate(source: source, destinations: [destination])
            Issue.record("Expected missing destination validation to fail.")
        } catch {
            #expect(error.localizedDescription == "Destination is not accessible: \(destination.path)")
        }
    }

    @Test func writableDestinationProbeIsRemoved() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        try TransferPreflight().validate(
            source: try requireDriveInfo(at: sourceURL),
            destinations: [try requireDriveInfo(at: destinationURL)]
        )

        #expect(
            !FileManager.default.fileExists(
                atPath: destinationURL.appendingPathComponent(".keykode_write_test").path
            )
        )
    }

    @Test func destinationThatCannotContainProbeUsesExistingWritableMessage() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let sourceURL = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destinationURL = temporaryDirectory.url.appendingPathComponent("destination-file")
        try FileManager.default.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        try Data("not a directory".utf8).write(to: destinationURL)

        do {
            try TransferPreflight().validate(
                source: try requireDriveInfo(at: sourceURL),
                destinations: [try requireDriveInfo(at: destinationURL)]
            )
            Issue.record("Expected non-directory destination probe to fail.")
        } catch {
            #expect(error.localizedDescription == "Destination is not writable: \(destinationURL.path)")
        }
    }
}
