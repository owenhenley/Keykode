import Foundation

@MainActor
protocol DockProgressTicker: AnyObject {
    func start(_ tick: @escaping @MainActor () -> Void)
    func stop()
}

@MainActor
final class TaskDockProgressTicker: DockProgressTicker {
    private let interval: Duration
    private var task: Task<Void, Never>?

    init(interval: Duration = .milliseconds(16)) {
        self.interval = interval
    }

    func start(_ tick: @escaping @MainActor () -> Void) {
        guard task == nil else { return }
        task = Task { @MainActor [interval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                tick()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
