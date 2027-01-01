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
    var onExpand: (() -> Void)? { get set }
    var onCollapse: (() -> Void)? { get set }
    var anchorFrame: CGRect? { get }
    var anchorWindow: AnyObject? { get }
    func endExpandedInterface()
}

@MainActor
protocol MenuBarPanelPresenting {
    func show(anchor: CGRect?, excludingWindow: AnyObject?)
    func hide()
}

@MainActor
protocol MenuBarStatusItemFactory {
    func makeStatusItem() -> any MenuBarStatusItem
    func removeStatusItem(_ item: any MenuBarStatusItem)
}

@MainActor
final class MenuBarController {
    private let factory: any MenuBarStatusItemFactory
    private let panelPresenter: any MenuBarPanelPresenting
    private let overallTransferProgress = OverallTransferProgress()
    private var statusItem: (any MenuBarStatusItem)?

    init(factory: any MenuBarStatusItemFactory, panelPresenter: any MenuBarPanelPresenting) {
        self.factory = factory
        self.panelPresenter = panelPresenter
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
            item.toolTip = "\(AppInfo.name) - Open"
            item.onExpand = { [weak self, weak item] in
                guard let self, let item else { return }
                self.panelPresenter.show(
                    anchor: item.anchorFrame,
                    excludingWindow: item.anchorWindow
                )
            }
            item.onCollapse = { [weak self] in
                self?.panelPresenter.hide()
            }
            statusItem = item
        } else if let statusItem {
            statusItem.endExpandedInterface()
            factory.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func updateProgress(_ progress: [Int: TransferProgress], destinationCount: Int) {
        guard destinationCount > 0 else {
            reset()
            return
        }

        overallTransferProgress.update(progress)
        let fractionCompleted = overallTransferProgress.fractionCompleted
        // Update icon based on progress
        if fractionCompleted >= 1 {
            statusItem?.state = .completed
            statusItem?.progressPercent = 100
        } else if fractionCompleted > 0 {
            statusItem?.state = .transferring
            statusItem?.progressPercent = Self.progressPercent(for: fractionCompleted)
        } else {
            statusItem?.state = .idle
            statusItem?.progressPercent = nil
        }
    }

    func reset() {
        overallTransferProgress.reset()
        statusItem?.state = .idle
        statusItem?.progressPercent = nil
    }

    func endExpandedInterface() {
        statusItem?.endExpandedInterface()
    }

    static func progressPercent(for fractionCompleted: Double) -> Int? {
        if fractionCompleted >= 1 { return 100 }
        guard fractionCompleted > 0 else { return nil }
        return min(99, max(1, Int(fractionCompleted * 100)))
    }
}
