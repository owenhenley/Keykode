import Foundation

enum TransferError: LocalizedError, Sendable {
    case noFilesFound(String)
    case allFilesSkipped(String, Int)
    case collapseNameConflict([String])
    case sourceNotAccessible(String)
    case sourceReadFailed(String, String)
    case destinationNotAccessible(String)
    case destinationNotWritable(String)
    case logWriteFailed(String)
    case sourceRereadMismatch(path: String, first: UInt64, second: UInt64)
    case destinationSizeMismatch(path: String, expected: Int64, actual: Int64)
    case destinationChecksumMismatch(path: String, expected: UInt64, actual: UInt64)
    case ioError(path: String, operation: String, reason: String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Transfer cancelled"
        case .noFilesFound(let path):
            return "No files found in source: \(path)"
        case .allFilesSkipped(let path, let count):
            return "All \(count) files in source were skipped by your settings: \(path)"
        case .collapseNameConflict(let paths):
            return "Can't collapse folder structure — these files would have the same name: \(paths.joined(separator: ", "))"
        case .sourceNotAccessible(let path):
            return "Source is not accessible: \(path)"
        case .sourceReadFailed(let path, let reason):
            return "Couldn't read “\(path)” in the source: \(reason)"
        case .destinationNotAccessible(let path):
            return "Destination is not accessible: \(path)"
        case .destinationNotWritable(let path):
            return "Destination is not writable: \(path)"
        case .logWriteFailed(let path):
            return "Could not write checksum log: \(path)"
        case .sourceRereadMismatch(let path, let first, let second):
            return "Source verification failed for \(path): the source read differently on the second pass (\(ChecksumLog.hashString(first)) vs \(ChecksumLog.hashString(second))). The card or reader may be faulty."
        case .destinationSizeMismatch(let path, let expected, let actual):
            return "Size check failed for \(path): expected \(expected) bytes, found \(actual)."
        case .destinationChecksumMismatch(let path, let expected, let actual):
            return "Checksum mismatch at \(path): source \(ChecksumLog.hashString(expected)), destination \(ChecksumLog.hashString(actual))."
        case .ioError(let path, let operation, let reason):
            return "\(operation) failed for \(path): \(reason)"
        }
    }
}
