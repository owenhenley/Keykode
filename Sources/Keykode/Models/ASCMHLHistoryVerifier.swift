import Foundation

struct ASCMHLHistoryVerification {
    let fileActions: [String: String]
    let hasNonXXH64History: Bool
}

enum ASCMHLHistoryVerifier {
    static func verify(
        files: [ASCMHLFileInput],
        history: ASCMHLHistorySnapshot?
    ) throws -> ASCMHLHistoryVerification {
        let currentPaths = Set(files.map(\.path))
        var actions: [String: String] = [:]

        if let history {
            for path in history.allFilePaths.sorted() where !currentPaths.contains(path) {
                throw TransferError.ascMHLHistoryMissingFile(path: path)
            }

            for file in files {
                guard let recordedHash = history.latestXXH64ByPath[file.path] else {
                    actions[file.path] = "original"
                    continue
                }
                let foundHash = ChecksumLog.hashString(file.hash)
                guard recordedHash == foundHash else {
                    throw TransferError.ascMHLHistoryMismatch(
                        path: file.path,
                        recorded: recordedHash,
                        found: foundHash
                    )
                }
                actions[file.path] = "verified"
            }

            if let mismatch = history.integrityMismatch {
                throw TransferError.ascMHLHistoryIntegrityMismatch(
                    path: mismatch.path,
                    expected: mismatch.expected,
                    actual: mismatch.actual
                )
            }
        } else {
            for file in files {
                actions[file.path] = "original"
            }
        }

        return ASCMHLHistoryVerification(
            fileActions: actions,
            hasNonXXH64History: history?.hasNonXXH64History ?? false
        )
    }
}
