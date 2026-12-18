import Foundation

enum CollapsedNameResolver {
    static func collapsedNames(for relativePaths: [String]) throws -> [String] {
        let components = relativePaths.map {
            $0.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        }
        let filenames = components.map { $0.last ?? "" }
        let parents = components.map { Array($0.dropLast()) }
        var depths = Array(repeating: 0, count: relativePaths.count)
        let duplicateDefaultGroups = Dictionary(
            grouping: relativePaths.indices,
            by: { filenames[$0].lowercased() }
        )
        .values
        .filter { $0.count > 1 }
        .sorted { ($0.min() ?? Int.max) < ($1.min() ?? Int.max) }

        for group in duplicateDefaultGroups {
            for index in group where !parents[index].isEmpty {
                depths[index] = 1
            }
            try resolveCollisions(
                in: group,
                relativePaths: relativePaths,
                filenames: filenames,
                parents: parents,
                depths: &depths,
                preserveOriginals: false
            )
        }

        try resolveCollisions(
            in: Array(relativePaths.indices),
            relativePaths: relativePaths,
            filenames: filenames,
            parents: parents,
            depths: &depths,
            preserveOriginals: true
        )
        return relativePaths.indices.map {
            candidateName(filename: filenames[$0], parents: parents[$0], depth: depths[$0])
        }
    }

    private static func resolveCollisions(
        in indices: [Int],
        relativePaths: [String],
        filenames: [String],
        parents: [[String]],
        depths: inout [Int],
        preserveOriginals: Bool
    ) throws {
        while true {
            let collisions = Dictionary(
                grouping: indices,
                by: {
                    candidateName(
                        filename: filenames[$0],
                        parents: parents[$0],
                        depth: depths[$0]
                    ).lowercased()
                }
            )
            .values
            .filter { $0.count > 1 }
            .sorted { ($0.min() ?? Int.max) < ($1.min() ?? Int.max) }

            guard let collision = collisions.first else { return }

            let fixed: [Int]
            if preserveOriginals {
                let originals = collision.filter { depths[$0] == 0 }
                if originals.count > 1 {
                    throw nameConflict(collision, relativePaths: relativePaths)
                }
                if let original = originals.first {
                    let exhaustedGenerated = collision.filter {
                        $0 != original && depths[$0] >= parents[$0].count
                    }
                    if !exhaustedGenerated.isEmpty {
                        throw nameConflict(collision, relativePaths: relativePaths)
                    }
                    fixed = [original]
                } else {
                    let exhausted = collision.filter { depths[$0] >= parents[$0].count }
                    if exhausted.count > 1 {
                        throw nameConflict(collision, relativePaths: relativePaths)
                    }
                    fixed = exhausted
                }
            } else {
                let exhausted = collision.filter { depths[$0] >= parents[$0].count }
                if exhausted.count > 1 {
                    throw nameConflict(collision, relativePaths: relativePaths)
                }
                fixed = exhausted
            }

            let toAdvance = collision.filter { !fixed.contains($0) }
            guard !toAdvance.isEmpty else {
                throw nameConflict(collision, relativePaths: relativePaths)
            }
            for index in toAdvance {
                depths[index] += 1
            }
        }
    }

    private static func candidateName(filename: String, parents: [String], depth: Int) -> String {
        guard depth > 0 else { return filename }
        let prefix = parents.suffix(depth).joined(separator: "_")
        return "\(prefix)_\(filename)"
    }

    private static func nameConflict(_ indices: [Int], relativePaths: [String]) -> TransferError {
        .collapseNameConflict(indices.sorted().map { relativePaths[$0] })
    }
}
