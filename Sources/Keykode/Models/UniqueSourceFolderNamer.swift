import Foundation

enum UniqueSourceFolderNamer {
    /// Gives each source a unique destination folder name, using macOS-style
    /// " 2", " 3", … suffixes for duplicate source names.
    static func uniqueNames(for names: [String]) -> [String] {
        var used = Set<String>()
        return names.map { base in
            var candidate = base
            var suffix = 2
            while used.contains(candidate.lowercased()) {
                candidate = "\(base) \(suffix)"
                suffix += 1
            }
            used.insert(candidate.lowercased())
            return candidate
        }
    }
}
