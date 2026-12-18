import Foundation
import Testing
@testable import Keykode

@Suite
struct ASCMHLGeneratorErrorTests {
    @Test func rejectsEmptyUnsafeAndDuplicateRelativePaths() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url.appendingPathComponent("media", isDirectory: true)
        try createFile(Data("clip".utf8), at: folder.appendingPathComponent("clip.mov"))

        do {
            _ = try generate(
                folder: folder,
                files: [verifiedFile(path: "", size: 0)],
                directories: []
            )
            Issue.record("Expected an empty relative path to fail.")
        } catch let TransferError.ascMHLWriteFailed(path, reason) {
            #expect(path.isEmpty)
            #expect(reason == "The transfer contains an empty or duplicate relative path.")
        }

        do {
            _ = try generate(
                folder: folder,
                files: [verifiedFile(path: "../outside.mov", size: 1)],
                directories: []
            )
            Issue.record("Expected a parent-traversal path to fail.")
        } catch let TransferError.ascMHLWriteFailed(path, reason) {
            #expect(path == "../outside.mov")
            #expect(reason == "The relative path is not safe for an ASC MHL.")
        }

        let existing = verifiedFile(path: "clip.mov", size: 4, hash: XXHash64.hash(Data("clip".utf8)))
        do {
            _ = try generate(folder: folder, files: [existing, existing], directories: [])
            Issue.record("Expected duplicate relative paths to fail.")
        } catch let TransferError.ascMHLWriteFailed(path, reason) {
            #expect(path == "clip.mov")
            #expect(reason == "The transfer contains an empty or duplicate relative path.")
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("ascmhl").path))
    }

    @Test func reportsMissingFileMetadataAndFileSizeMismatch() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url.appendingPathComponent("media", isDirectory: true)
        try createFile(Data("clip".utf8), at: folder.appendingPathComponent("clip.mov"))

        do {
            _ = try generate(
                folder: folder,
                files: [verifiedFile(path: "missing.mov", size: 0)],
                directories: []
            )
            Issue.record("Expected missing destination metadata to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == folder.appendingPathComponent("missing.mov").path)
            #expect(operation == "read file metadata")
            #expect(!reason.isEmpty)
        }

        do {
            _ = try generate(
                folder: folder,
                files: [verifiedFile(path: "clip.mov", size: 5, hash: XXHash64.hash(Data("clip".utf8)))],
                directories: []
            )
            Issue.record("Expected a destination file size mismatch to fail.")
        } catch let TransferError.destinationSizeMismatch(path, expected, actual) {
            #expect(path == folder.appendingPathComponent("clip.mov").path)
            #expect(expected == 5)
            #expect(actual == 4)
        }
    }

    @Test func reportsMissingDirectoryMetadataAndCollidingFileDirectoryPaths() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url.appendingPathComponent("media", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        do {
            _ = try generate(folder: folder, files: [], directories: ["missing"])
            Issue.record("Expected missing directory metadata to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == folder.appendingPathComponent("missing").path)
            #expect(operation == "read directory metadata")
            #expect(!reason.isEmpty)
        }

        let directory = folder.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let directorySize = try #require(
            FileManager.default.attributesOfItem(atPath: directory.path)[.size] as? Int64
        )
        do {
            _ = try generate(
                folder: folder,
                files: [verifiedFile(path: "nested", size: directorySize)],
                directories: ["nested"]
            )
            Issue.record("Expected a file/directory path collision to fail.")
        } catch let TransferError.ascMHLWriteFailed(path, reason) {
            #expect(path == "nested")
            #expect(reason == "The transfer contains colliding file and directory paths.")
        }
    }

    @Test func escapesXMLTextAndAttributesInTheRenderedManifest() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let folder = temporaryDirectory.url.appendingPathComponent("media", isDirectory: true)
        let contents = Data("clip".utf8)
        try createFile(contents, at: folder.appendingPathComponent("clip&one.txt"))

        let generation = try ASCMHLGenerator.generate(
            folderURL: folder,
            files: [
                VerifiedChecksumFile(
                    hash: XXHash64.hash(contents),
                    size: Int64(contents.count),
                    sourceRelativePath: "clip&one.txt",
                    destinationRelativePath: "clip&one.txt"
                )
            ],
            directories: [],
            createdAt: Date(timeIntervalSince1970: 1_577_934_245.123456),
            hostname: "host & <node> \"primary\" 'unit'",
            toolVersion: "1.0"
        )
        let manifestURL = folder.appendingPathComponent("ascmhl").appendingPathComponent(generation.filename)
        let manifest = try String(contentsOf: manifestURL, encoding: .utf8)

        #expect(manifest.contains("<hostname>host &amp; &lt;node&gt; &quot;primary&quot; &apos;unit&apos;</hostname>"))
        #expect(manifest.contains(">clip&amp;one.txt</path>"))
        #expect(try validateASCMHLXML(at: manifestURL, schemaName: "ASCMHL").status == 0)
        #expect(try ASCMHLHistory.read(from: folder)?.generations.first?.records.first?.path == "clip&one.txt")
    }
}

private func generate(
    folder: URL,
    files: [VerifiedChecksumFile],
    directories: [String]
) throws -> ASCMHLGeneration {
    try ASCMHLGenerator.generate(
        folderURL: folder,
        files: files,
        directories: directories,
        createdAt: Date(timeIntervalSince1970: 1_577_934_245),
        hostname: "keykode-test.local",
        toolVersion: "1.0"
    )
}

private func verifiedFile(
    path: String,
    size: Int64,
    hash: UInt64 = 0
) -> VerifiedChecksumFile {
    VerifiedChecksumFile(
        hash: hash,
        size: size,
        sourceRelativePath: path,
        destinationRelativePath: path
    )
}
