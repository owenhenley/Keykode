import Foundation

enum ASCMHLXMLRenderer {
    static func manifestXML(
        hostname: String,
        toolVersion: String,
        createdAt: Date,
        hashDate: Date,
        rootHashes: ASCMHLDirectoryHashes,
        records: [ASCMHLXMLRecord]
    ) -> String {
        let creationDate = iso8601(createdAt, includeFraction: false)
        let hashDateString = iso8601(hashDate, includeFraction: true)
        var lines = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<hashlist version=\"2.0\" xmlns=\"urn:ASC:MHL:v2.0\">",
            "  <creatorinfo>",
            "    <creationdate>\(xmlEscape(creationDate))</creationdate>",
            "    <hostname>\(xmlEscape(hostname))</hostname>",
            "    <tool version=\"\(xmlEscape(toolVersion))\">\(xmlEscape(AppInfo.name))</tool>",
            "  </creatorinfo>",
            "  <processinfo>",
            "    <process>transfer</process>",
            "    <roothash>",
            "      <content>",
            "        <xxh64 hashdate=\"\(hashDateString)\">\(rootHashes.content)</xxh64>",
            "      </content>",
            "      <structure>",
            "        <xxh64 hashdate=\"\(hashDateString)\">\(rootHashes.structure)</xxh64>",
            "      </structure>",
            "    </roothash>",
            "    <ignore>",
            "      <pattern>.DS_Store</pattern>",
            "      <pattern>ascmhl</pattern>",
            "      <pattern>ascmhl/</pattern>",
            "    </ignore>",
            "  </processinfo>",
            "  <hashes>",
        ]

        for record in records {
            lines.append(contentsOf: record.xmlLines(hashDate: hashDateString))
        }
        lines.append("  </hashes>")
        lines.append("</hashlist>")
        return lines.joined(separator: "\n") + "\n"
    }

    static func chainXML(_ entries: [ASCMHLChainEntry]) -> String {
        var lines = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<ascmhldirectory xmlns=\"urn:ASC:MHL:DIRECTORY:v2.0\">",
        ]
        for entry in entries {
            lines.append("  <hashlist sequencenr=\"\(entry.sequence)\">")
            lines.append("    <path>\(xmlEscape(entry.path))</path>")
            lines.append("    <c4>\(entry.c4)</c4>")
            lines.append("  </hashlist>")
        }
        lines.append("</ascmhldirectory>")
        return lines.joined(separator: "\n") + "\n"
    }

    static func iso8601(_ date: Date, includeFraction: Bool) -> String {
        let totalSeconds = date.timeIntervalSince1970
        let wholeSeconds = floor(totalSeconds)
        var microseconds = Int(((totalSeconds - wholeSeconds) * 1_000_000).rounded())
        let normalizedDate = Date(timeIntervalSince1970: wholeSeconds + (microseconds == 1_000_000 ? 1 : 0))
        if microseconds == 1_000_000 {
            microseconds = 0
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let dateString = formatter.string(from: normalizedDate)
        let fractional = includeFraction && microseconds > 0
            ? String(format: ".%06d", microseconds)
            : ""

        return "\(dateString)\(fractional)+00:00"
    }

    static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

enum ASCMHLXMLRecord {
    case file(ASCMHLFileInput, action: String)
    case directory(path: String, modificationDate: Date, hashes: ASCMHLDirectoryHashes)

    func xmlLines(hashDate: String) -> [String] {
        switch self {
        case .file(let file, let action):
            return [
                "    <hash>",
                "      <path size=\"\(file.size)\" lastmodificationdate=\"\(ASCMHLXMLRenderer.iso8601(file.modificationDate, includeFraction: true))\">\(ASCMHLXMLRenderer.xmlEscape(file.path))</path>",
                "      <xxh64 action=\"\(action)\" hashdate=\"\(hashDate)\">\(ChecksumLog.hashString(file.hash))</xxh64>",
                "    </hash>",
            ]
        case .directory(let path, let modificationDate, let hashes):
            return [
                "    <directoryhash>",
                "      <path lastmodificationdate=\"\(ASCMHLXMLRenderer.iso8601(modificationDate, includeFraction: true))\">\(ASCMHLXMLRenderer.xmlEscape(path))</path>",
                "      <content>",
                "        <xxh64 hashdate=\"\(hashDate)\">\(hashes.content)</xxh64>",
                "      </content>",
                "      <structure>",
                "        <xxh64 hashdate=\"\(hashDate)\">\(hashes.structure)</xxh64>",
                "      </structure>",
                "    </directoryhash>",
            ]
        }
    }
}
