import Darwin
import Foundation

struct ASCMHLDirectoryHashes: Equatable, Sendable {
    let content: String
    let structure: String
}

struct ASCMHLGeneration: Sendable {
    let filename: String
    let chainC4: String
    let rootHashes: ASCMHLDirectoryHashes
    let directoryHashes: [String: ASCMHLDirectoryHashes]
    let fileActions: [String: String]
    let hasNonXXH64History: Bool
}

enum ASCMHLGenerator {
    static var appVersion: String {
        AppInfo.version
    }

    static func generate(
        folderURL: URL,
        files: [VerifiedChecksumFile],
        directories: [String],
        createdAt: Date,
        hostname: String,
        toolVersion: String
    ) throws -> ASCMHLGeneration {
        let history = try ASCMHLHistory.read(from: folderURL)
        let fileInputs = try makeFileInputs(folderURL: folderURL, files: files)
        let verification = try ASCMHLHistoryVerifier.verify(files: fileInputs, history: history)
        let tree = try hashTree(
            folderURL: folderURL,
            files: fileInputs,
            directories: directories,
            createdAt: createdAt,
            actions: verification.fileActions
        )
        let historyURL = try prepareHistoryDirectory(for: folderURL)
        let existingHistory = try ASCMHLHistory.read(from: folderURL)
        return try appendGeneration(
            folderURL: folderURL,
            historyURL: historyURL,
            existingHistory: existingHistory,
            tree: tree,
            actions: verification.fileActions,
            hasNonXXH64History: verification.hasNonXXH64History,
            createdAt: createdAt,
            hostname: hostname,
            toolVersion: toolVersion
        )
    }

    private static func hashTree(
        folderURL: URL,
        files: [ASCMHLFileInput],
        directories: [String],
        createdAt: Date,
        actions: [String: String]
    ) throws -> ASCMHLTreeResult {
        let tree = try buildTree(
            folderURL: folderURL,
            files: files,
            directories: directories,
            createdAt: createdAt
        )
        var records: [ASCMHLXMLRecord] = []
        var directoryHashes: [String: ASCMHLDirectoryHashes] = [:]
        let rootHashes = visit(
            tree,
            relativePath: "",
            hashDate: createdAt,
            outputRecords: &records,
            directoryHashes: &directoryHashes,
            actions: actions
        )
        return ASCMHLTreeResult(
            records: records,
            rootHashes: rootHashes,
            directoryHashes: directoryHashes
        )
    }

    private static func prepareHistoryDirectory(for folderURL: URL) throws -> URL {
        let historyURL = folderURL.appendingPathComponent("ascmhl", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: historyURL, withIntermediateDirectories: true)
        } catch {
            throw TransferError.ascMHLWriteFailed(
                path: historyURL.path,
                reason: error.localizedDescription
            )
        }
        return historyURL
    }

    private static func appendGeneration(
        folderURL: URL,
        historyURL: URL,
        existingHistory: ASCMHLHistorySnapshot?,
        tree: ASCMHLTreeResult,
        actions: [String: String],
        hasNonXXH64History: Bool,
        createdAt: Date,
        hostname: String,
        toolVersion: String
    ) throws -> ASCMHLGeneration {
        let sequence = max(
            existingHistory?.maximumSequence ?? 0,
            try highestGenerationNumber(in: historyURL)
        ) + 1
        let filename = String(
            format: "%04d_%@_%@.mhl",
            sequence,
            folderURL.lastPathComponent,
            filenameDate(createdAt)
        )
        let manifestURL = historyURL.appendingPathComponent(filename)
        let manifest = ASCMHLXMLRenderer.manifestXML(
            hostname: hostname,
            toolVersion: toolVersion,
            createdAt: createdAt,
            hashDate: createdAt,
            rootHashes: tree.rootHashes,
            records: tree.records
        )
        let manifestData = Data(manifest.utf8)
        let chainC4 = ASCMHLC4.hash(manifestData)
        let chainEntry = ASCMHLChainEntry(sequence: sequence, path: filename, c4: chainC4)
        let chainEntries = (existingHistory?.chainEntries ?? []) + [chainEntry]
        let chainURL = historyURL.appendingPathComponent("ascmhl_chain.xml")

        try writeAtomically(manifestData, to: manifestURL)
        do {
            try writeAtomically(Data(ASCMHLXMLRenderer.chainXML(chainEntries).utf8), to: chainURL)
        } catch {
            try? FileManager.default.removeItem(at: manifestURL)
            throw error
        }

        return ASCMHLGeneration(
            filename: filename,
            chainC4: chainC4,
            rootHashes: tree.rootHashes,
            directoryHashes: tree.directoryHashes,
            fileActions: actions,
            hasNonXXH64History: hasNonXXH64History
        )
    }

    private static func makeFileInputs(
        folderURL: URL,
        files: [VerifiedChecksumFile]
    ) throws -> [ASCMHLFileInput] {
        var seenPaths = Set<String>()
        return try files.map { file in
            let path = normalizedRelativePath(file.destinationRelativePath)
            guard !path.isEmpty, seenPaths.insert(path).inserted else {
                throw TransferError.ascMHLWriteFailed(
                    path: path,
                    reason: "The transfer contains an empty or duplicate relative path."
                )
            }
            guard !path.split(separator: "/").contains(".."), !path.hasPrefix("/") else {
                throw TransferError.ascMHLWriteFailed(
                    path: path,
                    reason: "The relative path is not safe for an ASC MHL."
                )
            }

            let fileURL = folderURL.appendingPathComponent(path)
            let attributes: [FileAttributeKey: Any]
            do {
                attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            } catch {
                throw TransferError.ioError(
                    path: fileURL.path,
                    operation: "read file metadata",
                    reason: error.localizedDescription
                )
            }
            let actualSize = attributes[.size] as? Int64 ?? -1
            guard actualSize == file.size else {
                throw TransferError.destinationSizeMismatch(
                    path: fileURL.path,
                    expected: file.size,
                    actual: actualSize
                )
            }
            guard let modificationDate = attributes[.modificationDate] as? Date else {
                throw TransferError.ioError(
                    path: fileURL.path,
                    operation: "read modification date",
                    reason: "The filesystem did not provide a modification date."
                )
            }
            return ASCMHLFileInput(
                path: path,
                size: actualSize,
                hash: file.hash,
                modificationDate: modificationDate
            )
        }
    }

    private static func buildTree(
        folderURL: URL,
        files: [ASCMHLFileInput],
        directories: [String],
        createdAt: Date
    ) throws -> ASCMHLDirectoryNode {
        let root = ASCMHLDirectoryNode(path: "", modificationDate: createdAt)

        for path in directories where !path.isEmpty {
            let normalized = normalizedRelativePath(path)
            guard normalized != "ascmhl", !normalized.hasPrefix("ascmhl/") else { continue }
            try addDirectory(normalized, to: root, folderURL: folderURL, createdAt: createdAt)
        }

        for file in files {
            let components = file.path.split(separator: "/").map(String.init)
            guard let filename = components.last else { continue }
            let parentPath = components.dropLast().joined(separator: "/")
            if !parentPath.isEmpty {
                try addDirectory(parentPath, to: root, folderURL: folderURL, createdAt: createdAt)
            }
            var node = root
            for component in components.dropLast() {
                guard let directory = node.directories[component] else {
                    throw TransferError.ascMHLWriteFailed(
                        path: file.path,
                        reason: "The directory tree could not be constructed."
                    )
                }
                node = directory
            }
            guard node.files[filename] == nil, node.directories[filename] == nil else {
                throw TransferError.ascMHLWriteFailed(
                    path: file.path,
                    reason: "The transfer contains colliding file and directory paths."
                )
            }
            node.files[filename] = file
        }

        return root
    }

    private static func addDirectory(
        _ path: String,
        to root: ASCMHLDirectoryNode,
        folderURL: URL,
        createdAt: Date
    ) throws {
        var node = root
        var accumulatedPath: [String] = []
        for component in path.split(separator: "/").map(String.init) {
            accumulatedPath.append(component)
            let childPath = accumulatedPath.joined(separator: "/")
            if node.directories[component] == nil {
                let directoryURL = folderURL.appendingPathComponent(childPath, isDirectory: true)
                let attributes: [FileAttributeKey: Any]
                do {
                    attributes = try FileManager.default.attributesOfItem(atPath: directoryURL.path)
                } catch {
                    throw TransferError.ioError(
                        path: directoryURL.path,
                        operation: "read directory metadata",
                        reason: error.localizedDescription
                    )
                }
                guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                    throw TransferError.ioError(
                        path: directoryURL.path,
                        operation: "read directory metadata",
                        reason: "The path is not a directory."
                    )
                }
                node.directories[component] = ASCMHLDirectoryNode(
                    path: childPath,
                    modificationDate: attributes[.modificationDate] as? Date ?? createdAt
                )
            }
            guard let directory = node.directories[component] else {
                throw TransferError.ascMHLWriteFailed(
                    path: childPath,
                    reason: "The directory tree could not be constructed."
                )
            }
            node = directory
        }
    }

    private static func visit(
        _ node: ASCMHLDirectoryNode,
        relativePath: String,
        hashDate: Date,
        outputRecords: inout [ASCMHLXMLRecord],
        directoryHashes: inout [String: ASCMHLDirectoryHashes],
        actions: [String: String]
    ) -> ASCMHLDirectoryHashes {
        let directoryNames = node.directories.keys.sorted(by: utf8LessThan)
        let fileNames = node.files.keys.sorted(by: utf8LessThan)
        var childHashes: [String: ASCMHLDirectoryHashes] = [:]

        for name in directoryNames {
            guard let child = node.directories[name] else { continue }
            let childPath = relativePath.isEmpty ? name : "\(relativePath)/\(name)"
            let hashes = visit(
                child,
                relativePath: childPath,
                hashDate: hashDate,
                outputRecords: &outputRecords,
                directoryHashes: &directoryHashes,
                actions: actions
            )
            childHashes[name] = hashes
            directoryHashes[childPath] = hashes
        }

        for name in fileNames {
            guard let file = node.files[name] else { continue }
            outputRecords.append(
                .file(
                    file,
                    action: actions[file.path] ?? "original"
                )
            )
        }

        var contentChildren: [String] = []
        var structureChildren: [String] = []
        for name in (directoryNames + fileNames).sorted(by: utf8LessThan) {
            if let file = node.files[name] {
                let fileHash = ChecksumLog.hashString(file.hash)
                contentChildren.append(fileHash)
                structureChildren.append(structureChildHash(name: name, hash: fileHash))
            } else if let childHashes = childHashes[name] {
                contentChildren.append(childHashes.content)
                structureChildren.append(structureChildHash(name: name, hash: childHashes.structure))
            }
        }

        let hashes = ASCMHLDirectoryHashes(
            content: hashOfHashes(contentChildren),
            structure: hashOfHashes(structureChildren)
        )
        if !relativePath.isEmpty {
            outputRecords.append(
                .directory(
                    path: relativePath,
                    modificationDate: node.modificationDate,
                    hashes: hashes
                )
            )
        }
        return hashes
    }

    private static func highestGenerationNumber(in directory: URL) throws -> Int {
        let items: [URL]
        do {
            items = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )
        } catch {
            throw TransferError.ascMHLHistoryReadFailed(
                path: directory.path,
                reason: error.localizedDescription
            )
        }
        return items
            .filter { $0.pathExtension == "mhl" }
            .compactMap { Int($0.lastPathComponent.prefix(4)) }
            .max() ?? 0
    }

    private static func writeAtomically(_ data: Data, to destination: URL) throws {
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(
            ".\(destination.lastPathComponent).\(UUID().uuidString).keykode-partial"
        )
        do {
            try data.write(to: temporary)
            let result = temporary.path.withCString { sourcePath in
                destination.path.withCString { destinationPath in
                    Darwin.rename(sourcePath, destinationPath)
                }
            }
            guard result == 0 else {
                let reason = String(cString: Darwin.strerror(errno))
                throw TransferError.ascMHLWriteFailed(path: destination.path, reason: reason)
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            if let error = error as? TransferError {
                throw error
            }
            throw TransferError.ascMHLWriteFailed(
                path: destination.path,
                reason: error.localizedDescription
            )
        }
    }

    private static func hashOfHashes(_ hashes: [String]) -> String {
        var data = Data()
        for hash in hashes.sorted() {
            data.append(hashBytes(hash))
        }
        return ChecksumLog.hashString(XXHash64.hash(data))
    }

    private static func hashString(_ data: Data) -> String {
        ChecksumLog.hashString(XXHash64.hash(data))
    }

    private static func structureChildHash(name: String, hash: String) -> String {
        var data = Data(name.utf8)
        data.append(hashBytes(hash))
        return hashString(data)
    }

    private static func hashBytes(_ hash: String) -> Data {
        var data = Data()
        var index = hash.startIndex
        while index < hash.endIndex {
            let nextIndex = hash.index(index, offsetBy: 2)
            data.append(UInt8(hash[index..<nextIndex], radix: 16) ?? 0)
            index = nextIndex
        }
        return data
    }

    private static func normalizedRelativePath(_ path: String) -> String {
        path.split(separator: "/")
            .joined(separator: "/")
    }

    private static func utf8LessThan(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
    }

    private static func filenameDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd_HHmmss'Z'"
        return formatter.string(from: date)
    }

}

struct ASCMHLFileInput {
    let path: String
    let size: Int64
    let hash: UInt64
    let modificationDate: Date
}

private struct ASCMHLTreeResult {
    let records: [ASCMHLXMLRecord]
    let rootHashes: ASCMHLDirectoryHashes
    let directoryHashes: [String: ASCMHLDirectoryHashes]
}

private final class ASCMHLDirectoryNode {
    let path: String
    let modificationDate: Date
    var files: [String: ASCMHLFileInput] = [:]
    var directories: [String: ASCMHLDirectoryNode] = [:]

    init(path: String, modificationDate: Date) {
        self.path = path
        self.modificationDate = modificationDate
    }
}
