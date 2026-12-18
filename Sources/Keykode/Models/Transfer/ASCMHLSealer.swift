import Foundation

struct ASCMHLSealResult {
    let status: String
    let note: String?
}

struct ASCMHLSealer {
    func copyHistory(from source: URL, to destination: URL, collapsed: Bool) throws -> [String] {
        guard !collapsed else { return [] }
        return try ASCMHLHistory.copyHistory(from: source, to: destination)
    }

    func seal(
        folderURL: URL,
        sourceName: String,
        files: [VerifiedChecksumFile],
        directories: [String],
        createdAt: Date,
        hostname: String,
        toolVersion: String
    ) throws -> ASCMHLSealResult {
        let generation = try ASCMHLGenerator.generate(
            folderURL: folderURL,
            files: files,
            directories: directories,
            createdAt: createdAt,
            hostname: hostname,
            toolVersion: toolVersion
        )
        let note = generation.hasNonXXH64History
            ? "ASC MHL history contains no XXH64 records for prior files; those files are marked original."
            : nil
        return ASCMHLSealResult(
            status: "\(sourceName)/ascmhl/\(generation.filename)",
            note: note
        )
    }
}
