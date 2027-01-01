import Foundation

enum AutoSourceDiskMatcher {
    static let defaultPatterns: Set<String> = [
        "A*_*",
        "ARRI UDF",
        "B*_*",
        "EOS_DIGITAL",
        "NIKON *",
        "NO NAME",
        "OsmoAction",
        "SD_Card",
        "UNTITLED",
    ]

    static func patterns(from raw: String) -> [String] {
        raw.split(whereSeparator: { $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func matches(diskName: String, patterns: Set<String>) -> Bool {
        let name = Array(diskName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        return patterns.contains { pattern in
            wildcardMatch(name, pattern: Array(pattern.lowercased()))
        }
    }

    static func matches(diskName: String, patterns raw: String) -> Bool {
        matches(diskName: diskName, patterns: Set(patterns(from: raw)))
    }

    private static func wildcardMatch(_ name: [Character], pattern: [Character]) -> Bool {
        var nameIndex = 0
        var patternIndex = 0
        var starIndex: Int?
        var matchIndex = 0

        while nameIndex < name.count {
            if patternIndex < pattern.count,
               pattern[patternIndex] == name[nameIndex] || pattern[patternIndex] == "?" {
                nameIndex += 1
                patternIndex += 1
            } else if patternIndex < pattern.count, pattern[patternIndex] == "*" {
                starIndex = patternIndex
                matchIndex = nameIndex
                patternIndex += 1
            } else if let starIndex {
                patternIndex = starIndex + 1
                matchIndex += 1
                nameIndex = matchIndex
            } else {
                return false
            }
        }
        while patternIndex < pattern.count, pattern[patternIndex] == "*" {
            patternIndex += 1
        }
        return patternIndex == pattern.count
    }
}
