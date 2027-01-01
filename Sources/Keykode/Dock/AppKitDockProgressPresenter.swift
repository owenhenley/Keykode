import AppKit

/// Displays transfer progress using AppKit's built-in Dock progress bar.
@MainActor
protocol DockProgressDisplaying {
    func display(progress: Float, isIndeterminate: Bool)
}

@MainActor
final class AppKitDockProgressPresenter: DockProgressPresenting {
    private static let maxStepPerTick: Double = 0.01

    private let display: any DockProgressDisplaying
    private let ticker: any DockProgressTicker
    private var targetProgress: Double = 0
    private var displayedProgress: Double = 0
    private var isShowing = false

    init(
        display: any DockProgressDisplaying = SystemDockProgressDisplay(),
        ticker: any DockProgressTicker = TaskDockProgressTicker()
    ) {
        self.display = display
        self.ticker = ticker
    }

    func show(progress: Double) {
        let clamped = min(max(progress, 0), 1)
        targetProgress = clamped

        guard isShowing else {
            isShowing = true
            displayedProgress = clamped
            display.display(progress: Float(displayedProgress), isIndeterminate: false)
            return
        }

        if displayedProgress > targetProgress {
            displayedProgress = targetProgress
            display.display(progress: Float(displayedProgress), isIndeterminate: false)
        }

        if displayedProgress < targetProgress {
            ticker.start { [weak self] in
                self?.advance()
            }
        } else {
            ticker.stop()
        }
    }

    func clear() {
        ticker.stop()
        guard isShowing else { return }
        isShowing = false
        targetProgress = 0
        displayedProgress = 0
        display.display(progress: 1, isIndeterminate: false)
    }

    private func advance() {
        guard isShowing, displayedProgress < targetProgress else {
            ticker.stop()
            return
        }

        let remaining = targetProgress - displayedProgress
        displayedProgress = min(targetProgress, displayedProgress + min(Self.maxStepPerTick, remaining))
        display.display(progress: Float(displayedProgress), isIndeterminate: false)

        if displayedProgress >= targetProgress {
            ticker.stop()
        }
    }
}

/// Calls the AppKit method that drives the system-drawn Dock progress bar.
@MainActor
final class SystemDockProgressDisplay: DockProgressDisplaying {
    private static let progressSelector = NSSelectorFromString(
        "_displayProgressNotification:isIndeterminate:"
    )

    func display(progress: Float, isIndeterminate: Bool) {
        guard let app = NSApp else { return }
        let selector = Self.progressSelector
        guard app.responds(to: selector) else { return }
        typealias DisplayProgress = @convention(c) (AnyObject, Selector, Float, Bool) -> Void
        let implementation = app.method(for: selector)
        let displayProgress = unsafeBitCast(implementation, to: DisplayProgress.self)
        displayProgress(app, selector, progress, isIndeterminate)
    }
}
