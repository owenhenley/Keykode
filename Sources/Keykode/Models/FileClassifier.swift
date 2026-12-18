import Foundation
import UniformTypeIdentifiers

enum FileClassifier {
    private static let videoExtensions: Set<String> = [
        "mov", "mp4", "m4v", "mxf", "mts", "m2ts", "avi", "mkv",
        "r3d", "braw", "crm", "ari", "insv"
    ]

    static func isVideo(_ url: URL) -> Bool {
        let fileExtension = url.pathExtension.lowercased()
        if videoExtensions.contains(fileExtension) {
            return true
        }
        return UTType(filenameExtension: fileExtension)?.conforms(to: .movie) ?? false
    }
}
