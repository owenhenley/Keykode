import Foundation

enum MenuBarIconState: Equatable {
    case idle
    case transferring
    case completed
}

@MainActor
protocol MenuBarStatusItem: AnyObject {
    var state: MenuBarIconState { get set }
    var progressPercent: Int? { get set }
    var toolTip: String? { get set }
    var onActivate: (() -> Void)? { get set }
}

@MainActor
protocol MenuBarStatusItemFactory {
    func makeStatusItem() -> any MenuBarStatusItem
    func removeStatusItem(_ item: any MenuBarStatusItem)
}

@MainActor
final class MenuBarController {
    private let factory: any MenuBarStatusItemFactory
    private let onActivate: () -> Void
    private var statusItem: (any MenuBarStatusItem)?

    init(
        factory: any MenuBarStatusItemFactory,
        onActivate: @escaping () -> Void = {}
    ) {
        self.factory = factory
        self.onActivate = onActivate
    }

    var isEnabled: Bool {
        statusItem != nil
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            guard statusItem == nil else { return }
            let item = factory.makeStatusItem()
            item.state = .idle
            item.progressPercent = nil
            item.toolTip = "\(AppInfo.name) - Toggle window"
            item.onActivate = onActivate
            statusItem = item
        } else if let statusItem {
            factory.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func updateProgress(_ progress: [Int: TransferProgress], destinationCount: Int) {
        guard destinationCount > 0 else {
            reset()
            return
        }

        let averageProgress = Self.overallProgress(progress)
        // Update icon based on progress
        if averageProgress >= 1 {
            statusItem?.state = .completed
            statusItem?.progressPercent = 100
        } else if averageProgress > 0 {
            statusItem?.state = .transferring
            statusItem?.progressPercent = min(99, max(1, Int(averageProgress * 100)))
        } else {
            statusItem?.state = .idle
            statusItem?.progressPercent = nil
        }
    }

    func reset() {
        statusItem?.state = .idle
        statusItem?.progressPercent = nil
    }

    static func overallProgress(_ progress: [Int: TransferProgress]) -> Double {
        guard !progress.isEmpty else { return 0 }
        let totalProgress = progress.values.reduce(0.0) { $0 + $1.verificationProgress }
        return totalProgress / Double(progress.count)
    }
}
