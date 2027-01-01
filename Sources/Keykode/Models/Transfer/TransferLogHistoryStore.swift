import Foundation

enum TransferLogResult: Equatable, Sendable {
    case success
    case failure
}

struct TransferLogEntry: Identifiable, Equatable, Sendable {
    let fileName: String
    let fileURL: URL
    let result: TransferLogResult
    let sourcePath: String
    let destinationPath: String
    let startedAt: Date?
    let finishedAt: Date?
    let filesVerified: Int?
    let totalFiles: Int?
    let contents: String

    var id: String {
        fileURL.path
    }

    var sourceName: String {
        URL(fileURLWithPath: sourcePath).lastPathComponent
    }

    var destinationName: String {
        URL(fileURLWithPath: destinationPath).lastPathComponent
    }
}

protocol TransferLogHistoryStoring: AnyObject {
    func record(contents: String, originalFileName: String)
    func loadEntries() -> [TransferLogEntry]
}

final class TransferLogHistoryStore: TransferLogHistoryStoring {
    let directory: URL
    private let fileManager: FileManager

    init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(fileManager: fileManager)
    }

    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        return applicationSupport
            .appendingPathComponent(AppInfo.name, isDirectory: true)
            .appendingPathComponent("Transfer Logs", isDirectory: true)
    }

    func record(contents: String, originalFileName: String) {
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let fileName = uniqueFileName(for: originalFileName)
            let url = directory.appendingPathComponent(fileName)
            try Data(contents.utf8).write(to: url, options: .atomic)
        } catch {
            // History is a convenience copy; failure to save it must not fail the transfer.
        }
    }

    func loadEntries() -> [TransferLogEntry] {
        let urls = (try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls
            .filter { $0.pathExtension.lowercased() == "log" }
            .compactMap { url -> TransferLogEntry? in
                guard let contents = try? String(contentsOf: url, encoding: .utf8) else {
                    return nil
                }
                return Self.parse(contents: contents, fileName: url.lastPathComponent, fileURL: url)
            }
            .sorted { lhs, rhs in
                let lhsDate = lhs.startedAt ?? .distantPast
                let rhsDate = rhs.startedAt ?? .distantPast
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
                return lhs.fileName > rhs.fileName
            }
    }

    static func parse(contents: String, fileName: String, fileURL: URL) -> TransferLogEntry? {
        guard let resultValue = headerValue("Result", in: contents) else {
            return nil
        }
        let lines = contents.split(whereSeparator: \.isNewline)
        let filesLine = lines.first { $0.hasPrefix("Files:") }
            .map { String($0.dropFirst("Files:".count)).trimmingCharacters(in: .whitespaces) }
        let (verified, total) = parseFileCounts(filesLine)

        return TransferLogEntry(
            fileName: fileName,
            fileURL: fileURL,
            result: resultValue.uppercased() == "FAILURE" ? .failure : .success,
            sourcePath: headerValue("Source", in: contents) ?? "",
            destinationPath: headerValue("Destination", in: contents) ?? "",
            startedAt: headerValue("Started", in: contents).flatMap(parseDate),
            finishedAt: headerValue("Finished", in: contents).flatMap(parseDate),
            filesVerified: verified,
            totalFiles: total,
            contents: contents
        )
    }

    private func uniqueFileName(for originalFileName: String) -> String {
        let sanitized = originalFileName.isEmpty ? "Keykode.log" : originalFileName
        let nsName = sanitized as NSString
        let base = nsName.deletingPathExtension
        let ext = nsName.pathExtension
        let suffix = ext.isEmpty ? "" : ".\(ext)"

        var candidate = sanitized
        var index = 2
        while fileManager.fileExists(atPath: directory.appendingPathComponent(candidate).path) {
            candidate = "\(base)-\(index)\(suffix)"
            index += 1
        }
        return candidate
    }

    private static func headerValue(_ key: String, in contents: String) -> String? {
        let prefix = "\(key):"
        guard let line = contents.split(whereSeparator: \.isNewline).first(where: {
            $0.hasPrefix(prefix)
        }) else {
            return nil
        }
        return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
    }

    private static func parseFileCounts(_ value: String?) -> (Int?, Int?) {
        guard let value else { return (nil, nil) }
        let parts = value.split(separator: " ")
        guard parts.count >= 3,
              parts[1] == "of",
              let verified = Int(parts[0]),
              let total = Int(parts[2]) else {
            return (nil, nil)
        }
        return (verified, total)
    }

    private static func parseDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withColonSeparatorInTimeZone]
        return formatter.date(from: value)
    }
}
