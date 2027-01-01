import Foundation

/// Renders overall transfer progress in the app's Dock tile.
@MainActor
protocol DockProgressPresenting: AnyObject {
    func show(progress: Double)
    func clear()
}

@MainActor
final class DockProgressController {
    private let presenter: any DockProgressPresenting
    private var isShowing = false

    init(presenter: any DockProgressPresenting) {
        self.presenter = presenter
    }

    func updateProgress(_ progress: [Int: TransferProgress], destinationCount: Int) {
        guard destinationCount > 0, !progress.isEmpty else {
            reset()
            return
        }

        let fractionCompleted = TransferTimeEstimator.workFraction(progress)
        presenter.show(progress: fractionCompleted)
        isShowing = true
    }

    func reset() {
        guard isShowing else { return }
        presenter.clear()
        isShowing = false
    }
}
