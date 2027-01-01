import AppKit
import Combine
import SwiftUI

@main
struct KeykodeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var viewModel = TransferViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 800, minHeight: 600)
                .preferredColorScheme(.dark)
                .environmentObject(viewModel)
                .onAppear {
                    appDelegate.setViewModel(viewModel)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    openSettingsWindow(for: viewModel)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .appTermination) {
                Button("Quit \(AppInfo.name)") {
                    appDelegate.requestQuit()
                }
                .keyboardShortcut("q", modifiers: .command)
            }
        }
    }
}

@MainActor
func openSettingsWindow(
    for viewModel: TransferViewModel,
    activateApplication: () -> Void = { NSApp.activate(ignoringOtherApps: true) },
    showFirstWindow: () -> Void = { NSApp.windows.first?.makeKeyAndOrderFront(nil) }
) {
    activateApplication()
    showFirstWindow()
    viewModel.showingSettings = true
}

@MainActor
protocol AppWindow: AnyObject {
    var isVisible: Bool { get }
    func makeKeyAndOrderFront(_ sender: Any?)
}

extension NSWindow: AppWindow {}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var viewModel: TransferViewModel?
    private let settings: AppSettings
    private let statusItemFactory: any MenuBarStatusItemFactory
    private let windowProvider: () -> (any AppWindow)?
    private let activateApplication: () -> Void
    private let injectedPanelPresenter: (any MenuBarPanelPresenting)?
    private let injectedAutoSourceSelector: (any AutoSourceSelecting)?
    private let injectedDockProgressPresenter: (any DockProgressPresenting)?
    private let injectedTransferNotificationPresenter: (any TransferNotificationPresenting)?
    private let confirmQuitDuringTransfer: @MainActor () -> Bool
    private let terminateApplication: @MainActor () -> Void
    private let replyToTermination: @MainActor (Bool) -> Void
    private let dismissSheets: @MainActor () -> Void
    private var quitKeyMonitor: Any?
    private var isQuitPending = false
    private var isTerminationApproved = false
    var cancellables = Set<AnyCancellable>()

    var hasQuitKeyMonitor: Bool {
        quitKeyMonitor != nil
    }

    private lazy var menuBarPanel = MenuBarPanel(
        onOpen: { [weak self] in self?.showMainWindow() },
        onSettings: { [weak self] in self?.openSettingsFromPanel() },
        onQuit: { [weak self] in self?.requestQuit() },
        endExpandedInterface: { [weak self] in self?.menuBarController.endExpandedInterface() }
    )
    private lazy var menuBarController: MenuBarController = {
        let presenter: any MenuBarPanelPresenting
        if let injectedPanelPresenter {
            presenter = injectedPanelPresenter
        } else {
            presenter = menuBarPanel
        }
        return MenuBarController(factory: statusItemFactory, panelPresenter: presenter)
    }()
    private lazy var autoSourceSelector: any AutoSourceSelecting = {
        if let injectedAutoSourceSelector {
            return injectedAutoSourceSelector
        }
        return DiskSourceAutoSelector(settings: settings)
    }()
    private lazy var dockProgressController = DockProgressController(
        presenter: injectedDockProgressPresenter ?? AppKitDockProgressPresenter()
    )
    private lazy var transferNotificationPresenter: any TransferNotificationPresenting = {
        if let injectedTransferNotificationPresenter {
            return injectedTransferNotificationPresenter
        }
        return UserNotificationTransferPresenter()
    }()

    override convenience init() {
        self.init(settings: .shared, statusItemFactory: AppKitMenuBarStatusItemFactory())
    }

    init(
        settings: AppSettings,
        statusItemFactory: any MenuBarStatusItemFactory,
        windowProvider: @escaping () -> (any AppWindow)? = { NSApp.windows.first },
        activateApplication: @escaping () -> Void = { NSApp.activate(ignoringOtherApps: true) },
        panelPresenter: (any MenuBarPanelPresenting)? = nil,
        autoSourceSelector: (any AutoSourceSelecting)? = nil,
        dockProgressPresenter: (any DockProgressPresenting)? = nil,
        transferNotificationPresenter: (any TransferNotificationPresenting)? = nil,
        confirmQuitDuringTransfer: @escaping @MainActor () -> Bool = AppDelegate.presentTransferQuitWarning,
        terminateApplication: @escaping @MainActor () -> Void = { NSApp.terminate(nil) },
        replyToTermination: @escaping @MainActor (Bool) -> Void = { NSApp.reply(toApplicationShouldTerminate: $0) },
        dismissSheets: @escaping @MainActor () -> Void = AppDelegate.dismissAttachedSheets
    ) {
        self.settings = settings
        self.statusItemFactory = statusItemFactory
        self.windowProvider = windowProvider
        self.activateApplication = activateApplication
        injectedPanelPresenter = panelPresenter
        injectedAutoSourceSelector = autoSourceSelector
        injectedDockProgressPresenter = dockProgressPresenter
        injectedTransferNotificationPresenter = transferNotificationPresenter
        self.confirmQuitDuringTransfer = confirmQuitDuringTransfer
        self.terminateApplication = terminateApplication
        self.replyToTermination = replyToTermination
        self.dismissSheets = dismissSheets
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Force dark mode
        NSApp.appearance = NSAppearance(named: .darkAqua)

        // Create menu bar item if enabled
        if settings.showMenuBarIcon {
            menuBarController.setEnabled(true)
        }

        installQuitKeyMonitor()
        installQuitAppleEventHandler()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let quitKeyMonitor {
            NSEvent.removeMonitor(quitKeyMonitor)
            self.quitKeyMonitor = nil
        }
        NSAppleEventManager.shared().removeEventHandler(
            forEventClass: Self.quitEventClass,
            andEventID: Self.quitEventID
        )
        autoSourceSelector.stop()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isTerminationApproved {
            return .terminateNow
        }
        guard let viewModel, viewModel.isTransferring else {
            return .terminateNow
        }
        if isQuitPending {
            return .terminateLater
        }
        guard confirmQuitDuringTransfer() else {
            return .terminateCancel
        }
        isQuitPending = true
        viewModel.cancelTransfer()
        guard viewModel.isTransferring else {
            isQuitPending = false
            isTerminationApproved = true
            return .terminateNow
        }
        viewModel.$isTransferring
            .filter { !$0 }
            .first()
            .sink { [weak self] _ in
                guard let self else { return }
                self.isQuitPending = false
                self.isTerminationApproved = true
                self.replyToTermination(true)
            }
            .store(in: &cancellables)
        return .terminateLater
    }

    func requestQuit() {
        guard !isQuitPending else { return }
        guard let viewModel, viewModel.isTransferring else {
            finishQuit()
            return
        }
        guard confirmQuitDuringTransfer() else { return }
        isQuitPending = true
        viewModel.cancelTransfer()
        guard viewModel.isTransferring else {
            finishQuit()
            return
        }
        viewModel.$isTransferring
            .filter { !$0 }
            .first()
            .sink { [weak self] _ in
                self?.finishQuit()
            }
            .store(in: &cancellables)
    }

    func handleQuitKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard Self.isQuitKeyEquivalent(event) else { return event }
        requestQuit()
        return nil
    }

    private func finishQuit() {
        isQuitPending = false
        isTerminationApproved = true
        viewModel?.showingSettings = false
        dismissSheets()
        terminateApplication()
    }

    /// Routes Dock-icon, Apple-menu and system-shutdown quits through `requestQuit`,
    /// because AppKit ignores `NSApp.terminate` while a sheet is attached.
    @objc func handleQuitAppleEvent(
        _ event: NSAppleEventDescriptor,
        withReplyEvent reply: NSAppleEventDescriptor
    ) {
        requestQuit()
    }

    private static let quitEventClass = AEEventClass(kCoreEventClass)
    private static let quitEventID = AEEventID(kAEQuitApplication)

    private func installQuitAppleEventHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleQuitAppleEvent(_:withReplyEvent:)),
            forEventClass: Self.quitEventClass,
            andEventID: Self.quitEventID
        )
    }

    private func installQuitKeyMonitor() {
        guard quitKeyMonitor == nil else { return }
        let handledEvent = QuitKeyEventBox()
        quitKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            MainActor.assumeIsolated {
                handledEvent.value = self.handleQuitKeyEvent(event)
            }
            return handledEvent.value
        }
    }

    static func isQuitKeyEquivalent(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command else { return false }
        return event.charactersIgnoringModifiers?.lowercased() == "q"
    }

    static func makeQuitWhileTransferringAlert() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Transfer in Progress"
        alert.informativeText = "Quitting will cancel the current transfer and remove the file in progress. Files already copied and verified stay on the destinations."
        let cancelButton = alert.addButton(withTitle: "Cancel")
        cancelButton.keyEquivalent = "\r"
        let continueButton = alert.addButton(withTitle: "Continue")
        continueButton.keyEquivalent = ""
        return alert
    }

    static func presentTransferQuitWarning() -> Bool {
        confirmsQuit(makeQuitWhileTransferringAlert().runModal())
    }

    static func confirmsQuit(_ response: NSApplication.ModalResponse) -> Bool {
        response == .alertSecondButtonReturn
    }

    static func dismissAttachedSheets() {
        for window in NSApp.windows {
            if let sheet = window.attachedSheet {
                window.endSheet(sheet)
            }
        }
    }

    func setViewModel(_ viewModel: TransferViewModel) {
        self.viewModel = viewModel
        autoSourceSelector.start(viewModel: viewModel)
        if injectedPanelPresenter == nil {
            menuBarPanel.setViewModel(viewModel)
        }

        // Observe transfer progress changes
        viewModel.$transferProgress
            .sink { [weak self, weak viewModel] progress in
                let destinationCount = viewModel?.destinationDrives.count ?? 0
                self?.menuBarController.updateProgress(
                    progress,
                    destinationCount: destinationCount
                )
                self?.dockProgressController.updateProgress(
                    progress,
                    destinationCount: destinationCount
                )
            }
            .store(in: &cancellables)

        // Observe isTransferring to reset when done
        viewModel.$isTransferring
            .sink { [weak self] isTransferring in
                if !isTransferring {
                    self?.menuBarController.reset()
                    self?.dockProgressController.reset()
                }
            }
            .store(in: &cancellables)

        // Notify when a transfer finishes
        viewModel.$lastTransferCompletion
            .compactMap { $0 }
            .filter(\.shouldSendNotification)
            .sink { [weak self] completion in
                self?.transferNotificationPresenter.notifyTransferCompleted(completion)
            }
            .store(in: &cancellables)

        // Observe menu bar setting
        settings.$showMenuBarIcon
            .sink { [weak self] showIcon in
                self?.menuBarController.setEnabled(showIcon)
            }
            .store(in: &cancellables)
    }

    func showMainWindow() {
        windowProvider()?.makeKeyAndOrderFront(nil)
        activateApplication()
    }

    private func openSettingsFromPanel() {
        guard let viewModel else { return }
        openSettingsWindow(
            for: viewModel,
            activateApplication: activateApplication,
            showFirstWindow: { self.windowProvider()?.makeKeyAndOrderFront(nil) }
        )
    }
}

/// Carries the monitor's `NSEvent?` result back across the `MainActor.assumeIsolated`
/// boundary (NSEvent is not Sendable, but the monitor always runs on the main thread).
private final class QuitKeyEventBox: @unchecked Sendable {
    var value: NSEvent?
}
