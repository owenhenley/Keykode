import Foundation
import Testing
@testable import Keykode

@Suite
struct ASCMHLHistoryTests {
    @Test func historyReadReturnsNilWhenAbsent() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        #expect(try ASCMHLHistory.read(from: temporaryDirectory.url) == nil)
    }

    @Test func historyPathMustBeADirectory() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let historyURL = temporaryDirectory.url.appendingPathComponent("ascmhl")
        try Data("not a directory".utf8).write(to: historyURL)

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected a non-directory history path to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path == historyURL.path)
            #expect(reason == "The history path is not a directory.")
        }
    }

    @Test func emptyHistoryWithoutChainOrGenerationFilesIsAccepted() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        try FileManager.default.createDirectory(
            at: temporaryDirectory.url.appendingPathComponent("ascmhl", isDirectory: true),
            withIntermediateDirectories: true
        )

        let optionalHistory = try ASCMHLHistory.read(from: temporaryDirectory.url)
        let history = try #require(optionalHistory)
        #expect(history.generations.isEmpty)
        #expect(history.maximumSequence == 0)
        #expect(!history.hasNonXXH64History)
    }

    @Test func generationFilesWithoutAChainAreRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let historyURL = temporaryDirectory.url.appendingPathComponent("ascmhl", isDirectory: true)
        try FileManager.default.createDirectory(at: historyURL, withIntermediateDirectories: true)
        try Data("<hashlist/>".utf8).write(to: historyURL.appendingPathComponent("0001_history.mhl"))

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected generations without a chain file to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path == historyURL.appendingPathComponent("ascmhl_chain.xml").path)
            #expect(reason == "The generation files have no chain file.")
        }
    }

    @Test func malformedChainXMLIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let historyURL = temporaryDirectory.url.appendingPathComponent("ascmhl", isDirectory: true)
        try FileManager.default.createDirectory(at: historyURL, withIntermediateDirectories: true)
        let chainURL = historyURL.appendingPathComponent("ascmhl_chain.xml")
        try Data("<ascmhldirectory>".utf8).write(to: chainURL)

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected malformed chain XML to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path == chainURL.path)
            #expect(!reason.isEmpty)
        }
    }

    @Test func chainWithoutEntriesIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let chain = """
        <?xml version="1.0" encoding="UTF-8"?>
        <ascmhldirectory xmlns="urn:ASC:MHL:DIRECTORY:v2.0"></ascmhldirectory>
        """
        try writeChain(Data(chain.utf8), in: temporaryDirectory.url)

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected an empty chain to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("ascmhl_chain.xml"))
            #expect(reason == "The chain contains no generations.")
        }
    }

    @Test func chainReferencesMustResolveToAnExistingGeneration() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        try writeChain(
            chainXML([ASCMHLChainEntry(sequence: 1, path: "0001_missing.mhl", c4: "c4missing")]),
            in: temporaryDirectory.url
        )

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected a missing chain entry to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("0001_missing.mhl"))
            #expect(reason == "The chain references a missing generation.")
        }
    }

    @Test func unsafeGenerationPathIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        try writeChain(
            chainXML([ASCMHLChainEntry(sequence: 1, path: "../outside.mhl", c4: "c4outside")]),
            in: temporaryDirectory.url
        )

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected an unsafe generation path to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("ascmhl"))
            #expect(reason == "The chain contains an unsafe generation path.")
        }
    }

    @Test func absoluteGenerationPathIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        try writeChain(
            chainXML([ASCMHLChainEntry(sequence: 1, path: "/outside.mhl", c4: "c4outside")]),
            in: temporaryDirectory.url
        )

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected an absolute generation path to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("ascmhl"))
            #expect(reason == "The chain contains an unsafe generation path.")
        }
    }

    @Test func unreadableGenerationFileIsReported() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let path = "0001_directory.mhl"
        let historyURL = temporaryDirectory.url.appendingPathComponent("ascmhl", isDirectory: true)
        try FileManager.default.createDirectory(
            at: historyURL.appendingPathComponent(path, isDirectory: true),
            withIntermediateDirectories: true
        )
        try writeChain(
            chainXML([ASCMHLChainEntry(sequence: 1, path: path, c4: "c4directory")]),
            in: temporaryDirectory.url
        )

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected reading a generation directory as a manifest to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(errorPath, reason) {
            #expect(errorPath == historyURL.appendingPathComponent(path).path)
            #expect(!reason.isEmpty)
        }
    }

    @Test func malformedManifestXMLIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let path = "0001_broken.mhl"
        let manifest = Data("<hashlist>".utf8)
        try writeGeneration(path: path, data: manifest, sequence: 1, in: temporaryDirectory.url)

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected malformed manifest XML to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("0001_broken.mhl"))
            #expect(!reason.isEmpty)
        }
    }

    @Test func unsafeMediaPathInAManifestIsRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0">
              <hashes>
                <hash>
                  <path size="4">../outside.mov</path>
                  <xxh64 action="original" hashdate="2020-01-01T00:00:00+00:00">deadbeef</xxh64>
                </hash>
              </hashes>
            </hashlist>
            """.utf8
        )
        try writeGeneration(path: "0001_unsafe.mhl", data: manifest, sequence: 1, in: temporaryDirectory.url)

        do {
            _ = try ASCMHLHistory.read(from: temporaryDirectory.url)
            Issue.record("Expected an unsafe media path to fail.")
        } catch let TransferError.ascMHLHistoryReadFailed(path, reason) {
            #expect(path.hasSuffix("0001_unsafe.mhl"))
            #expect(reason == "The generation contains an unsafe media path.")
        }
    }

    @Test func unknownHashAlgorithmsRemainOriginalAndAreReportedAsNonXXH64History() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0">
              <hashes>
                <hash>
                  <path size="4">clip.mov</path>
                  <sha999 action="original" hashdate="2020-01-01T00:00:00+00:00">deadbeef</sha999>
                </hash>
              </hashes>
            </hashlist>
            """.utf8
        )
        try writeGeneration(path: "0001_unknown.mhl", data: manifest, sequence: 1, in: folder)

        let optionalHistory = try ASCMHLHistory.read(from: folder)
        let history = try #require(optionalHistory)
        let record = try #require(history.generations.first?.records.first)
        #expect(record.hashes["sha999"] == "deadbeef")
        #expect(record.actions["sha999"] == "original")
        #expect(history.hasNonXXH64History)

        let verification = try ASCMHLHistoryVerifier.verify(
            files: [
                ASCMHLFileInput(
                    path: "clip.mov",
                    size: 4,
                    hash: XXHash64.hash(Data("clip".utf8)),
                    modificationDate: Date(timeIntervalSince1970: 1_704_164_645)
                )
            ],
            history: history
        )
        #expect(verification.fileActions == ["clip.mov": "original"])
        #expect(verification.hasNonXXH64History)
    }

    @Test func generationNumberUsesHighestExistingSequenceAcrossGaps() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url.appendingPathComponent("gaps", isDirectory: true)
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0"></hashlist>
            """.utf8
        )
        let firstPath = "0001_gaps_first.mhl"
        let thirdPath = "0003_gaps_third.mhl"
        try createFile(manifest, at: folder.appendingPathComponent("ascmhl/\(firstPath)"))
        try createFile(manifest, at: folder.appendingPathComponent("ascmhl/\(thirdPath)"))
        try writeChain(
            chainXML([
                ASCMHLChainEntry(sequence: 1, path: firstPath, c4: ASCMHLC4.hash(manifest)),
                ASCMHLChainEntry(sequence: 3, path: thirdPath, c4: ASCMHLC4.hash(manifest)),
            ]),
            in: folder
        )

        let generation = try ASCMHLGenerator.generate(
            folderURL: folder,
            files: [],
            directories: [],
            createdAt: Date(timeIntervalSince1970: 1_704_164_645),
            hostname: "keykode-test.local",
            toolVersion: "1.0"
        )

        #expect(generation.filename == "0004_gaps_2024-01-02_030405Z.mhl")
        #expect(try ASCMHLHistory.read(from: folder)?.maximumSequence == 4)
    }

    @Test func copyHistoryPreservesExistingChainAndRefusesConflicts() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let sourceManifest = source.appendingPathComponent("ascmhl/0001_source_2020-01-01_000000Z.mhl")
        let manifestBytes = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0"></hashlist>
            """.utf8
        )
        try createFile(manifestBytes, at: sourceManifest)
        let c4 = ASCMHLC4.hash(manifestBytes)
        let chain = """
        <?xml version="1.0" encoding="UTF-8"?>
        <ascmhldirectory xmlns="urn:ASC:MHL:DIRECTORY:v2.0">
          <hashlist sequencenr="1">
            <path>0001_source_2020-01-01_000000Z.mhl</path>
            <c4>\(c4)</c4>
          </hashlist>
        </ascmhldirectory>
        """
        try Data(chain.utf8).write(to: source.appendingPathComponent("ascmhl/ascmhl_chain.xml"))

        let copied = try ASCMHLHistory.copyHistory(from: source, to: destination)
        #expect(copied == [
            "ascmhl/0001_source_2020-01-01_000000Z.mhl",
            "ascmhl/ascmhl_chain.xml",
        ])
        #expect(
            try Data(contentsOf: destination.appendingPathComponent("ascmhl/0001_source_2020-01-01_000000Z.mhl"))
                == manifestBytes
        )
        #expect(try ASCMHLHistory.read(from: destination)?.chainEntries.count == 1)

        let conflictingManifest = destination.appendingPathComponent("ascmhl/0001_source_2020-01-01_000000Z.mhl")
        try Data((String(decoding: manifestBytes, as: UTF8.self) + "\n<!-- changed -->").utf8)
            .write(to: conflictingManifest)
        do {
            _ = try ASCMHLHistory.copyHistory(from: source, to: destination)
            Issue.record("Expected a conflict when an existing generation differs.")
        } catch let TransferError.ascMHLHistoryConflict(path) {
            #expect(path == conflictingManifest.path)
        } catch {
            Issue.record("Expected ascMHLHistoryConflict, got \(error).")
        }
    }

    @Test func matchingDestinationHistoryMergesAncillaryFiles() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let manifestPath = "0001_source_2020-01-01_000000Z.mhl"
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0"></hashlist>
            """.utf8
        )
        try writeGeneration(path: manifestPath, data: manifest, sequence: 1, in: source)
        try writeGeneration(path: manifestPath, data: manifest, sequence: 1, in: destination)
        let sourceNote = source.appendingPathComponent("ascmhl/notes/history.txt")
        try createFile(Data("card notes".utf8), at: sourceNote)

        let copied = try ASCMHLHistory.copyHistory(from: source, to: destination)

        #expect(copied.isEmpty)
        #expect(
            try Data(contentsOf: destination.appendingPathComponent("ascmhl/notes/history.txt"))
                == Data("card notes".utf8)
        )
        #expect(try ASCMHLHistory.read(from: destination)?.chainEntries.count == 1)
    }

    @Test func conflictingDestinationChainEntriesAreRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0"></hashlist>
            """.utf8
        )
        try writeGeneration(path: "0001_source.mhl", data: manifest, sequence: 1, in: source)
        try writeGeneration(path: "0001_other.mhl", data: manifest, sequence: 1, in: destination)

        do {
            _ = try ASCMHLHistory.copyHistory(from: source, to: destination)
            Issue.record("Expected non-matching chain entries to conflict.")
        } catch let TransferError.ascMHLHistoryConflict(path) {
            #expect(path == destination.appendingPathComponent("ascmhl").path)
        }
    }

    @Test func conflictingAncillaryFilesAreRejected() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        let manifestPath = "0001_source_2020-01-01_000000Z.mhl"
        let manifest = Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <hashlist version="2.0" xmlns="urn:ASC:MHL:v2.0"></hashlist>
            """.utf8
        )
        try writeGeneration(path: manifestPath, data: manifest, sequence: 1, in: source)
        try writeGeneration(path: manifestPath, data: manifest, sequence: 1, in: destination)
        let sourceNote = source.appendingPathComponent("ascmhl/notes/history.txt")
        let destinationNote = destination.appendingPathComponent("ascmhl/notes/history.txt")
        try createFile(Data("source note".utf8), at: sourceNote)
        try createFile(Data("destination note".utf8), at: destinationNote)

        do {
            _ = try ASCMHLHistory.copyHistory(from: source, to: destination)
            Issue.record("Expected differing ancillary history files to conflict.")
        } catch let TransferError.ascMHLHistoryConflict(path) {
            #expect(path == destinationNote.path)
        }
    }
}

private func chainXML(_ entries: [ASCMHLChainEntry]) -> Data {
    var lines = [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<ascmhldirectory xmlns=\"urn:ASC:MHL:DIRECTORY:v2.0\">",
    ]
    for entry in entries {
        lines.append("  <hashlist sequencenr=\"\(entry.sequence)\">")
        lines.append("    <path>\(entry.path)</path>")
        lines.append("    <c4>\(entry.c4)</c4>")
        lines.append("  </hashlist>")
    }
    lines.append("</ascmhldirectory>")
    return Data((lines.joined(separator: "\n") + "\n").utf8)
}

private func writeChain(_ data: Data, in folder: URL) throws {
    let historyURL = folder.appendingPathComponent("ascmhl", isDirectory: true)
    try FileManager.default.createDirectory(at: historyURL, withIntermediateDirectories: true)
    try data.write(
        to: historyURL.appendingPathComponent("ascmhl_chain.xml"),
        options: .atomic
    )
}

private func writeGeneration(path: String, data: Data, sequence: Int, in folder: URL) throws {
    try createFile(data, at: folder.appendingPathComponent("ascmhl/\(path)"))
    let entry = ASCMHLChainEntry(sequence: sequence, path: path, c4: ASCMHLC4.hash(data))
    try writeChain(chainXML([entry]), in: folder)
}
