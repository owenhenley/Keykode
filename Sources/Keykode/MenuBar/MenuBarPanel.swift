import AppKit
import SwiftUI

@MainActor
final class MenuBarPanel: MenuBarPanelPresenting {
    private let state = MenuBarPanelViewState()
    private let onOpen: () -> Void
    private let onSettings: () -> Void
    private let onQuit: () -> Void
    private let endExpandedInterface: () -> Void
    private let panel: MenuBarPanelWindow
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?

    init(
        onOpen: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        endExpandedInterface: @escaping () -> Void
    ) {
        self.onOpen = onOpen
        self.onSettings = onSettings
        self.onQuit = onQuit
        self.endExpandedInterface = endExpandedInterface
        panel = MenuBarPanelWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 1),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.onCancel = { [weak self] in self?.endExpandedInterface() }
        updateContentView()
    }

    func setViewModel(_ viewModel: TransferViewModel) {
        state.setViewModel(viewModel)
    }

    func show(anchor: CGRect?, excludingWindow: AnyObject?) {
        panel.contentView?.layoutSubtreeIfNeeded()
        let panelSize = panel.contentView?.fittingSize ?? panel.frame.size
        panel.setContentSize(panelSize)

        let screenFrame = visibleFrame(for: anchor)
        let fallbackAnchor = CGRect(x: screenFrame.midX, y: screenFrame.maxY, width: 0, height: 0)
        let origin = Self.panelOrigin(
            anchor: anchor ?? fallbackAnchor,
            panelSize: panelSize,
            screenFrame: screenFrame
        )
        panel.setFrameOrigin(origin)
        panel.invalidateShadow()
        panel.makeKeyAndOrderFront(nil)
        installMouseMonitors(excludingWindow: excludingWindow)
    }

    func hide() {
        removeMouseMonitors()
        panel.orderOut(nil)
    }

    static func panelOrigin(anchor: CGRect, panelSize: CGSize, screenFrame: CGRect) -> CGPoint {
        let maxX = max(screenFrame.minX, screenFrame.maxX - panelSize.width)
        let maxY = max(screenFrame.minY, screenFrame.maxY - panelSize.height)
        let x = min(max(anchor.midX - panelSize.width / 2, screenFrame.minX), maxX)
        let y = min(max(anchor.minY - 4 - panelSize.height, screenFrame.minY), maxY)
        return CGPoint(x: x, y: y)
    }

    private func visibleFrame(for anchor: CGRect?) -> CGRect {
        if let anchor,
           let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) {
            return screen.visibleFrame
        }
        if let visibleFrame = NSScreen.main?.visibleFrame {
            return visibleFrame
        }
        return CGRect(origin: .zero, size: panel.frame.size)
    }

    private func updateContentView() {
        let view = MenuBarPanelView(
            state: state,
            onOpen: { [weak self] in self?.onOpen() },
            onSettings: { [weak self] in self?.onSettings() },
            onQuit: { [weak self] in self?.onQuit() },
            onDismiss: { [weak self] in self?.endExpandedInterface() }
        )
        let hostingView = NSHostingView(rootView: view)
        hostingView.appearance = NSAppearance(named: .darkAqua)
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        hostingView.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hostingView
        panel.setContentSize(size)
    }

    private func installMouseMonitors(excludingWindow: AnyObject?) {
        guard localMouseMonitor == nil, globalMouseMonitor == nil else { return }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] event in
            guard let self,
                  self.panel.isVisible,
                  event.window !== self.panel,
                  event.window !== excludingWindow else {
                return event
            }
            self.endExpandedInterface()
            return event
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] _ in
            Task { @MainActor in self?.endExpandedInterface() }
        }
    }

    private func removeMouseMonitors() {
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }

}

@MainActor
private final class MenuBarPanelWindow: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
