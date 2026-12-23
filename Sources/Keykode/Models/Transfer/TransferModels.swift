import Foundation

struct TransferProgress: Sendable {
    var totalFiles: Int
    var currentFileIndex: Int
    var transferBytes: Int64
    var totalBytes: Int64
    var verificationBytes: Int64
    var state: TransferState

    var transferProgress: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(transferBytes) / Double(totalBytes)
    }

    var verificationProgress: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(verificationBytes) / Double(totalBytes)
    }
}

enum TransferState: Equatable, Sendable {
    case transferring
    case verifying
    case completed
    case failed
    case cancelled
}

struct FileInfo: Sendable {
    let url: URL
    let relativePath: String
    let size: Int64
    let destinationRelativePath: String

    init(
        url: URL,
        relativePath: String,
        size: Int64,
        destinationRelativePath: String? = nil
    ) {
        self.url = url
        self.relativePath = relativePath
        self.size = size
        self.destinationRelativePath = destinationRelativePath ?? relativePath
    }
}

enum SkippedFileReason: Sendable {
    case ignoredExtension
    case notVideoFile

    var logDescription: String {
        switch self {
        case .ignoredExtension:
            return "ignored extension"
        case .notVideoFile:
            return "not a video file"
        }
    }
}

struct SkippedFileInfo: Sendable {
    let file: FileInfo
    let reason: SkippedFileReason
}

struct DestinationChecksumReport {
    var verified: [VerifiedChecksumFile] = []
    var failed: [FailedChecksumFile] = []
    var notTransferred: [FileInfo] = []
    var historyCopied: [String] = []
    var ascMHLStatus: String?
    var ascMHLNote: String?
    var ascMHLError: String?
}
