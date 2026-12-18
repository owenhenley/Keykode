import AppKit

@MainActor
final class AppKitMenuBarStatusItem: NSObject, MenuBarStatusItem {
    private let statusItem: NSStatusItem

    var statusButton: NSStatusBarButton? {
        statusItem.button
    }

    var state: MenuBarIconState {
        didSet { updateImage() }
    }

    var progressPercent: Int? {
        didSet {
            updateProgressText()
            updateImage()
        }
    }

    var toolTip: String? {
        didSet { statusItem.button?.toolTip = toolTip }
    }

    var onActivate: (() -> Void)? {
        didSet {
            statusItem.button?.target = self
            statusItem.button?.action = #selector(activate)
        }
    }

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
        state = .idle
        progressPercent = nil
        super.init()
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 0, weight: .regular)
        updateProgressText()
        // Use a system icon first to ensure it shows up
        updateImage()
    }

    func removeFromStatusBar() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    @objc private func activate() {
        onActivate?()
    }

    private func updateImage() {
        let symbolName: String
        let description: String
        switch state {
        case .idle:
            symbolName = "sdcard"
            description = AppInfo.name
        case .transferring:
            symbolName = "sdcard"
            let percent = progressPercent.map { " \($0)%" } ?? ""
            description = "\(AppInfo.name) - Transferring\(percent)"
        case .completed:
            symbolName = "sdcard.fill"
            description = "\(AppInfo.name) - Complete"
        }
        statusItem.button?.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: description
        )
    }

    private func updateProgressText() {
        guard let progressPercent else {
            statusItem.button?.title = ""
            statusItem.button?.imagePosition = .imageOnly
            return
        }

        statusItem.button?.title = " \(progressPercent)%"
        statusItem.button?.imagePosition = .imageLeft
    }
}

@MainActor
struct AppKitMenuBarStatusItemFactory: MenuBarStatusItemFactory {
    func makeStatusItem() -> any MenuBarStatusItem {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        return AppKitMenuBarStatusItem(statusItem: statusItem)
    }

    func removeStatusItem(_ item: any MenuBarStatusItem) {
        guard let appKitItem = item as? AppKitMenuBarStatusItem else { return }
        appKitItem.removeFromStatusBar()
    }
}
