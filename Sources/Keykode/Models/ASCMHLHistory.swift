import Foundation

struct ASCMHLChainEntry: Equatable, Sendable {
    let sequence: Int
    let path: String
    let c4: String
}

struct ASCMHLHistoryFileRecord: Sendable {
    let path: String
    let size: Int64?
    let hashes: [String: String]
    let actions: [String: String]
}

struct ASCMHLHistoryGeneration: Sendable {
    let chainEntry: ASCMHLChainEntry
    let records: [ASCMHLHistoryFileRecord]
    let actualC4: String
}

struct ASCMHLHistorySnapshot: Sendable {
    let generations: [ASCMHLHistoryGeneration]
    let latestXXH64ByPath: [String: String]
    let allFilePaths: Set<String>
    let pathsWithOtherHashesOnly: Set<String>

    var chainEntries: [ASCMHLChainEntry] {
        generations.map(\.chainEntry)
    }

    var maximumSequence: Int {
        generations.map(\.chainEntry.sequence).max() ?? 0
    }

    var hasNonXXH64History: Bool {
        !pathsWithOtherHashesOnly.isEmpty
    }

    var integrityMismatch: (path: String, expected: String, actual: String)? {
        generations.first { $0.chainEntry.c4 != $0.actualC4 }.map {
            ($0.chainEntry.path, $0.chainEntry.c4, $0.actualC4)
        }
    }
}

enum ASCMHLHistory {
    static func copyHistory(from sourceFolder: URL, to destinationFolder: URL) throws -> [String] {
        let sourceHistory = sourceFolder.appendingPathComponent("ascmhl", isDirectory: true)
        guard FileManager.default.fileExists(atPath: sourceHistory.path) else {
            return []
        }

        let destinationHistory = destinationFolder.appendingPathComponent("ascmhl", isDirectory: true)
        try FileManager.default.createDirectory(at: destinationFolder, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: destinationHistory.path) {
            let sourceSnapshot = try read(from: sourceFolder)
            let destinationSnapshot = try read(from: destinationFolder)
            let destinationEntries = Dictionary(
                uniqueKeysWithValues: (destinationSnapshot?.chainEntries ?? []).map { ($0.path, $0.c4) }
            )

            for entry in sourceSnapshot?.chainEntries ?? [] {
                guard destinationEntries[entry.path] == entry.c4 else {
                    throw TransferError.ascMHLHistoryConflict(path: destinationHistory.path)
                }
                let sourceManifest = try safeHistoryURL(entry.path, in: sourceHistory)
                let destinationManifest = try safeHistoryURL(entry.path, in: destinationHistory)
                guard FileManager.default.fileExists(atPath: destinationManifest.path),
                      let sourceData = try? Data(contentsOf: sourceManifest),
                      let destinationData = try? Data(contentsOf: destinationManifest),
                      ASCMHLC4.hash(sourceData) == entry.c4,
                      ASCMHLC4.hash(destinationData) == entry.c4 else {
                    throw TransferError.ascMHLHistoryConflict(path: destinationManifest.path)
                }
            }

            for sourceFile in try regularFiles(in: sourceHistory) {
                let relativePath = relativePath(of: sourceFile, in: sourceHistory)
                if relativePath == "ascmhl_chain.xml" || relativePath.hasSuffix(".mhl") {
                    continue
                }
                let destinationFile = destinationHistory.appendingPathComponent(relativePath)
                if FileManager.default.fileExists(atPath: destinationFile.path) {
                    guard try Data(contentsOf: sourceFile) == Data(contentsOf: destinationFile) else {
                        throw TransferError.ascMHLHistoryConflict(path: destinationFile.path)
                    }
                } else {
                    try FileManager.default.createDirectory(
                        at: destinationFile.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try FileManager.default.copyItem(at: sourceFile, to: destinationFile)
                }
            }
            return []
        }

        let temporaryHistory = destinationFolder.appendingPathComponent(
            ".ascmhl-\(UUID().uuidString).keykode-partial",
            isDirectory: true
        )
        do {
            try FileManager.default.copyItem(at: sourceHistory, to: temporaryHistory)
            try FileManager.default.moveItem(at: temporaryHistory, to: destinationHistory)
        } catch {
            try? FileManager.default.removeItem(at: temporaryHistory)
            throw TransferError.ioError(
                path: destinationHistory.path,
                operation: "copy ASC MHL history",
                reason: error.localizedDescription
            )
        }

        return try regularFiles(in: destinationHistory)
            .map { "ascmhl/\(relativePath(of: $0, in: destinationHistory))" }
            .sorted()
    }

    static func read(from folderURL: URL) throws -> ASCMHLHistorySnapshot? {
        let historyURL = folderURL.appendingPathComponent("ascmhl", isDirectory: true)
        guard FileManager.default.fileExists(atPath: historyURL.path) else {
            return nil
        }

        let values = try historyURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory == true else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: historyURL.path,
                reason: "The history path is not a directory."
            )
        }

        guard let chainEntries = try chainEntries(in: historyURL) else {
            return emptySnapshot()
        }
        let generations = try loadGenerations(chainEntries, from: historyURL)
        return snapshot(from: generations)
    }

    private static func chainEntries(in historyURL: URL) throws -> [ASCMHLChainEntry]? {
        let chainURL = historyURL.appendingPathComponent("ascmhl_chain.xml")
        guard FileManager.default.fileExists(atPath: chainURL.path) else {
            let manifests = try regularFiles(in: historyURL).filter { $0.pathExtension == "mhl" }
            guard manifests.isEmpty else {
                throw TransferError.ascMHLHistoryReadFailed(
                    path: chainURL.path,
                    reason: "The generation files have no chain file."
                )
            }
            return nil
        }
        return try ASCMHLHistoryParser.parseChain(at: chainURL)
    }

    private static func loadGenerations(
        _ entries: [ASCMHLChainEntry],
        from historyURL: URL
    ) throws -> [ASCMHLHistoryGeneration] {
        try entries.map { entry in
            let manifestURL = try safeHistoryURL(entry.path, in: historyURL)
            guard FileManager.default.fileExists(atPath: manifestURL.path) else {
                throw TransferError.ascMHLHistoryReadFailed(
                    path: manifestURL.path,
                    reason: "The chain references a missing generation."
                )
            }
            let data: Data
            do {
                data = try Data(contentsOf: manifestURL)
            } catch {
                throw TransferError.ascMHLHistoryReadFailed(
                    path: manifestURL.path,
                    reason: error.localizedDescription
                )
            }
            let records = try ASCMHLHistoryParser.parseManifest(data, at: manifestURL)
            guard records.allSatisfy({ isSafeMediaPath($0.path) }) else {
                throw TransferError.ascMHLHistoryReadFailed(
                    path: manifestURL.path,
                    reason: "The generation contains an unsafe media path."
                )
            }
            return ASCMHLHistoryGeneration(
                chainEntry: entry,
                records: records,
                actualC4: ASCMHLC4.hash(data)
            )
        }
    }

    private static func snapshot(
        from generations: [ASCMHLHistoryGeneration]
    ) -> ASCMHLHistorySnapshot {
        var latestXXH64ByPath: [String: String] = [:]
        var allFilePaths = Set<String>()
        var pathsWithOtherHashesOnly = Set<String>()
        for generation in generations {
            for record in generation.records {
                allFilePaths.insert(record.path)
                if let xxh64 = record.hashes["xxh64"] {
                    latestXXH64ByPath[record.path] = xxh64.lowercased()
                    pathsWithOtherHashesOnly.remove(record.path)
                } else if record.hashes.keys.contains(where: { $0 != "c4" }) {
                    pathsWithOtherHashesOnly.insert(record.path)
                }
            }
        }

        return ASCMHLHistorySnapshot(
            generations: generations,
            latestXXH64ByPath: latestXXH64ByPath,
            allFilePaths: allFilePaths,
            pathsWithOtherHashesOnly: pathsWithOtherHashesOnly
        )
    }

    private static func emptySnapshot() -> ASCMHLHistorySnapshot {
        ASCMHLHistorySnapshot(
            generations: [],
            latestXXH64ByPath: [:],
            allFilePaths: [],
            pathsWithOtherHashesOnly: []
        )
    }

    private static func safeHistoryURL(_ relativePath: String, in historyURL: URL) throws -> URL {
        guard !relativePath.hasPrefix("/"),
              !relativePath.split(separator: "/").contains("..") else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: historyURL.path,
                reason: "The chain contains an unsafe generation path."
            )
        }
        let fileURL = historyURL.appendingPathComponent(relativePath).standardizedFileURL
        let rootComponents = historyURL.standardizedFileURL.pathComponents
        guard fileURL.pathComponents.starts(with: rootComponents) else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: historyURL.path,
                reason: "The chain contains an unsafe generation path."
            )
        }
        return fileURL
    }

    private static func isSafeMediaPath(_ path: String) -> Bool {
        !path.isEmpty &&
            !path.hasPrefix("/") &&
            !path.split(separator: "/").contains("..") &&
            !path.split(separator: "/").contains(".")
    }

    private static func regularFiles(in directory: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: directory.path,
                reason: "Could not enumerate the history folder."
            )
        }
        var files: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            let isDirectory = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory ?? false
            if !isDirectory {
                files.append(url)
            }
        }
        return files
    }

    private static func relativePath(of url: URL, in directory: URL) -> String {
        let rootComponents = directory.standardizedFileURL.pathComponents
        let fileComponents = url.standardizedFileURL.pathComponents
        return fileComponents.dropFirst(rootComponents.count).joined(separator: "/")
    }
}
