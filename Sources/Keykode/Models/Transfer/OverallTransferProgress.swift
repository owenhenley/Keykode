import Foundation

@MainActor
final class OverallTransferProgress {
    private var manager = ProgressManager(totalCount: nil)
    private var hasProgress = false
    private var totalBytes: Int64 = 0

    var fractionCompleted: Double {
        guard hasProgress, totalBytes > 0 else { return 0 }
        return manager.reporter.fractionCompleted
    }

    func update(_ progress: [Int: TransferProgress]) {
        let totalBytes = progress.values.reduce(Int64.zero) { $0 + $1.totalBytes }
        let completedBytes = progress.values.reduce(Int64.zero) { $0 + $1.verificationBytes }
        hasProgress = !progress.isEmpty
        self.totalBytes = totalBytes
        manager.setCounts { completed, total in
            completed = Int(clamping: completedBytes)
            total = Int(clamping: totalBytes)
        }
    }

    func reset() {
        manager = ProgressManager(totalCount: nil)
        hasProgress = false
        totalBytes = 0
    }
}
