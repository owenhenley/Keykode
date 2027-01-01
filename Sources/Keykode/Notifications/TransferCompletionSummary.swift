import Foundation

struct TransferCompletionSummary: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case completed
        case failed(String)
        case cancelled(manually: Bool)
    }

    let outcome: Outcome
    let sourceNames: [String]
    let destinationNames: [String]
    let fileCount: Int
    let byteCount: Int64

    var notificationTitle: String {
        switch outcome {
        case .completed:
            return "Transfer Complete"
        case .failed:
            return "Transfer Failed"
        case .cancelled:
            return "Transfer Cancelled"
        }
    }

    var notificationBody: String {
        switch outcome {
        case .completed:
            let files = fileCount == 1 ? "1 file" : "\(fileCount) files"
            let sizeSuffix = formattedByteCount.map { " (\($0))" } ?? ""
            let sources = Self.list(sourceNames)
            let destinations = Self.list(destinationNames)
            return "\(files)\(sizeSuffix) copied from \(sources) to \(destinations)."
        case .failed(let message):
            return message
        case .cancelled:
            let sources = Self.list(sourceNames)
            let destinations = Self.list(destinationNames)
            return "The transfer from \(sources) to \(destinations) was cancelled."
        }
    }

    var shouldSendNotification: Bool {
        if case .cancelled(manually: true) = outcome {
            return false
        }
        return true
    }

    private var formattedByteCount: String? {
        guard byteCount > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: byteCount)
    }

    private static func list(_ names: [String]) -> String {
        switch names.count {
        case 0:
            return "Unknown"
        case 1:
            return names[0]
        case 2:
            return "\(names[0]) and \(names[1])"
        default:
            return names.dropLast().joined(separator: ", ") + ", and " + names[names.count - 1]
        }
    }
}
