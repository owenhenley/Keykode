import Foundation

struct VerifiedChecksumFile {
    let hash: UInt64
    let size: Int64
    let sourceRelativePath: String
    let destinationRelativePath: String
}

struct FailedChecksumFile {
    let sourceRelativePath: String
    let destinationRelativePath: String
    let reason: String
    let sourceHash: UInt64?
    let destinationHash: UInt64?
}

enum ChecksumLog {
    static func logFileName(sourceName: String, date: Date, success: Bool) -> String {
        var forbiddenCharacters = CharacterSet(charactersIn: "/:\\?*\"<>|")
        forbiddenCharacters.formUnion(.newlines)
        let sanitizedName = sourceName.unicodeScalars
            .map { forbiddenCharacters.contains($0) ? "_" : String($0) }
            .joined()

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let suffix = success ? "success" : "failure"
        return "\(AppInfo.name)_\(sanitizedName)_\(formatter.string(from: date))_\(suffix).log"
    }

    static func hashString(_ hash: UInt64) -> String {
        String(format: "%016llx", hash)
    }

    static func verifiedLine(_ file: VerifiedChecksumFile) -> String {
        "\(hashString(file.hash))  \(file.size)  \(filePath(file.destinationRelativePath, from: file.sourceRelativePath))"
    }

    static func failedLine(_ file: FailedChecksumFile) -> String {
        var reason = file.reason
        if let sourceHash = file.sourceHash, let destinationHash = file.destinationHash {
            reason += " (source \(hashString(sourceHash)) destination \(hashString(destinationHash)))"
        }
        return "\(filePath(file.destinationRelativePath, from: file.sourceRelativePath))  \(reason)"
    }

    static func render(
        sourcePath: String,
        destinationPath: String,
        startedAt: Date,
        finishedAt: Date,
        success: Bool,
        collapseFolderStructure: Bool,
        verificationMode: VerificationMode,
        ascMHL: String,
        ascMHLNote: String?,
        historyCopied: [String],
        verified: [VerifiedChecksumFile],
        failed: [FailedChecksumFile],
        notTransferred: [FileInfo],
        skipped: [SkippedFileInfo],
        totalFiles: Int,
        totalBytes: Int64,
        errorMessage: String?
    ) -> String {
        let verifiedBytes = verified.reduce(Int64(0)) { $0 + $1.size }
        var lines = [
            "\(AppInfo.name) Checksum Report",
            "Result:       \(success ? "SUCCESS" : "FAILURE")",
            "Algorithm:    XXH64",
            "Verification: \(verificationDescription(for: verificationMode))",
            "ASC MHL:       \(ascMHL)",
            "Layout:       \(collapseFolderStructure ? "Collapsed" : "Original folder structure")",
            "Source:       \(sourcePath)",
            "Destination:  \(destinationPath)",
            "Started:      \(iso8601String(startedAt))",
            "Finished:     \(iso8601String(finishedAt))",
            "Files:        \(verified.count) of \(totalFiles) verified",
            "Bytes:        \(verifiedBytes) of \(totalBytes)",
            "Skipped:      \(skipped.count)"
        ]

        if let ascMHLNote {
            lines.append("ASC MHL note: \(oneLine(ascMHLNote))")
        }

        if !success {
            lines.append("Error:        \(oneLine(errorMessage ?? "Unknown error"))")
        }

        lines.append("")
        lines.append("== Verified ==")
        lines.append(contentsOf: verified.isEmpty ? ["(none)"] : verified.map(verifiedLine))

        if !historyCopied.isEmpty {
            lines.append("")
            lines.append("== ASC MHL History Copied ==")
            lines.append(contentsOf: historyCopied.sorted())
        }

        if !success {
            lines.append("")
            lines.append("== Failed ==")
            lines.append(contentsOf: failed.isEmpty ? ["(none)"] : failed.map(failedLine))
            lines.append("")
            lines.append("== Not transferred ==")
            lines.append(
                contentsOf: notTransferred.isEmpty
                    ? ["(none)"]
                    : notTransferred.map { filePath($0.destinationRelativePath, from: $0.relativePath) }
            )
        }

        lines.append("")
        lines.append("== Skipped ==")
        lines.append(
            contentsOf: skipped.isEmpty
                ? ["(none)"]
                : skipped.map { "\($0.file.relativePath)  (\($0.reason.logDescription))" }
        )
        return lines.joined(separator: "\n") + "\n"
    }

    private static func verificationDescription(for mode: VerificationMode) -> String {
        switch mode {
        case .transfer:
            return "Transfer (XXH64 computed while copying; destination size checked)"
        case .source:
            return "Source (source read twice with XXH64; destination size checked)"
        case .sourceAndDestination:
            return "Source & Destination (source read twice and every destination read back with XXH64)"
        }
    }

    static func iso8601String(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withInternetDateTime, .withColonSeparatorInTimeZone]
        return formatter.string(from: date)
    }

    private static func filePath(_ destinationRelativePath: String, from sourceRelativePath: String) -> String {
        guard destinationRelativePath != sourceRelativePath else {
            return destinationRelativePath
        }
        return "\(destinationRelativePath)  (from \(sourceRelativePath))"
    }

    private static func oneLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
