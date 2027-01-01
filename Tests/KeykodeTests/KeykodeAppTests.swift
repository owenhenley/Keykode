import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct KeykodeAppTests {
    @Test func appDelegateAppliesSettingsAndObservesTransferViewModel() throws {
        let application = NSApplication.shared
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)
        let factory = FakeStatusItemFactory()
        let panelPresenter = FakeMenuBarPanelPresenter()
        let autoSourceSelector = FakeAutoSourceSelector()
        let delegate = AppDelegate(
            settings: settings,
            statusItemFactory: factory,
            windowProvider: { nil },
            panelPresenter: panelPresenter,
            autoSourceSelector: autoSourceSelector
        )

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))

        #expect(application.appearance?.name == .darkAqua)
        #expect(factory.createCount == 1)
        #expect(delegate.hasQuitKeyMonitor)

        let viewModel = TransferViewModel(settings: settings)
        delegate.setViewModel(viewModel)
        #expect(delegate.viewModel === viewModel)
        #expect(autoSourceSelector.startCount == 1)
        #expect(autoSourceSelector.startedViewModel === viewModel)
        #expect(factory.createCount == 1)
        factory.item?.onExpand?()
        #expect(panelPresenter.showCount == 1)

        settings.showMenuBarIcon = false
        #expect(factory.removeCount == 1)
        #expect(panelPresenter.hideCount == 1)

        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(!delegate.hasQuitKeyMonitor)
        #expect(autoSourceSelector.stopCount == 1)
    }

    @Test func dockProgressTracksTransferAndClearsWhenFinished() {
        _ = NSApplication.shared
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)
        let dockPresenter = FakeDockProgressPresenter()
        let delegate = AppDelegate(
            settings: settings,
            statusItemFactory: FakeStatusItemFactory(),
            windowProvider: { nil },
            activateApplication: {},
            panelPresenter: FakeMenuBarPanelPresenter(),
            dockProgressPresenter: dockPresenter
        )
        let viewModel = TransferViewModel(settings: settings)
        delegate.setViewModel(viewModel)

        #expect(dockPresenter.shownProgress.isEmpty)
        #expect(dockPresenter.clearCount == 0)

        viewModel.destinationDrives = [makeDriveInfo(at: URL(fileURLWithPath: "/Volumes/Destination"))]
        viewModel.isTransferring = true
        viewModel.transferProgress = [
            0: makeTransferProgress(transferBytes: 400, totalBytes: 1_000, state: .transferring)
        ]

        #expect(dockPresenter.shownProgress == [0.2])

        viewModel.isTransferring = false
        #expect(dockPresenter.clearCount == 1)
    }

    @Test func transferCompletionSendsANotification() {
        _ = NSApplication.shared
        let settings = AppSettings(store: InMemorySettingsStore())
        let notificationPresenter = FakeTransferNotificationPresenter()
        let delegate = AppDelegate(
            settings: settings,
            statusItemFactory: FakeStatusItemFactory(),
            windowProvider: { nil },
            activateApplication: {},
            panelPresenter: FakeMenuBarPanelPresenter(),
            dockProgressPresenter: FakeDockProgressPresenter(),
            transferNotificationPresenter: notificationPresenter
        )
        let viewModel = TransferViewModel(settings: settings)
        delegate.setViewModel(viewModel)

        let completion = TransferCompletionSummary(
            outcome: .completed,
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 2,
            byteCount: 1_000
        )
        viewModel.lastTransferCompletion = completion

        #expect(notificationPresenter.completions == [completion])
    }

    @Test func manualCancellationDoesNotSendANotification() {
        _ = NSApplication.shared
        let settings = AppSettings(store: InMemorySettingsStore())
        let notificationPresenter = FakeTransferNotificationPresenter()
        let delegate = AppDelegate(
            settings: settings,
            statusItemFactory: FakeStatusItemFactory(),
            windowProvider: { nil },
            activateApplication: {},
            panelPresenter: FakeMenuBarPanelPresenter(),
            dockProgressPresenter: FakeDockProgressPresenter(),
            transferNotificationPresenter: notificationPresenter
        )
        let viewModel = TransferViewModel(settings: settings)
        delegate.setViewModel(viewModel)

        viewModel.lastTransferCompletion = TransferCompletionSummary(
            outcome: .cancelled(manually: true),
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 1,
            byteCount: 1_000
        )
        #expect(notificationPresenter.completions.isEmpty)

        let automaticCancellation = TransferCompletionSummary(
            outcome: .cancelled(manually: false),
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 1,
            byteCount: 1_000
        )
        viewModel.lastTransferCompletion = automaticCancellation
        #expect(notificationPresenter.completions == [automaticCancellation])
    }

    @Test func openMainWindowAlwaysShowsAndActivatesTheProvidedWindow() {
        let window = FakeAppWindow()
        var activationCount = 0

        let delegate = AppDelegate(
            settings: AppSettings(store: InMemorySettingsStore()),
            statusItemFactory: FakeStatusItemFactory(),
            windowProvider: { window },
            activateApplication: { activationCount += 1 },
            panelPresenter: FakeMenuBarPanelPresenter()
        )

        delegate.showMainWindow()
        #expect(window.isVisible)
        #expect(activationCount == 1)

        delegate.showMainWindow()
        #expect(window.isVisible)
        #expect(activationCount == 2)
    }

    @Test func settingsCommandOpensSettingsForTheViewModel() {
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        var activationCount = 0
        var windowPresentationCount = 0

        openSettingsWindow(
            for: viewModel,
            activateApplication: { activationCount += 1 },
            showFirstWindow: { windowPresentationCount += 1 }
        )

        #expect(activationCount == 1)
        #expect(windowPresentationCount == 1)
        #expect(viewModel.showingSettings)
    }

    @Test func requestQuitTerminatesWithoutWarningWhenIdleEvenWithSettingsOpen() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { events.append("confirm"); return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.showingSettings = true
        delegate.setViewModel(viewModel)

        delegate.requestQuit()

        #expect(events == ["dismissSheets", "terminate"])
        #expect(!viewModel.showingSettings)
    }

    @Test func requestQuitDuringTransferAsksAndCancelKeepsTransferring() {
        var events: [String] = []
        var confirmCalls = 0
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; return false },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        delegate.requestQuit()

        #expect(confirmCalls == 1)
        #expect(events.isEmpty)
        #expect(viewModel.isTransferring)
    }

    @Test func requestQuitDuringTransferCancelsAndTerminatesAfterTransferStops() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { events.append("confirm"); return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        delegate.requestQuit()
        #expect(events == ["confirm"])
        #expect(viewModel.isTransferring)

        viewModel.isTransferring = false
        #expect(events == ["confirm", "dismissSheets", "terminate"])
    }

    @Test func applicationShouldTerminateAllowsQuitWhenIdleOrSettingsOpen() {
        var confirmCalls = 0
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; return true },
            onEvent: { _ in }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.showingSettings = true
        delegate.setViewModel(viewModel)

        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        #expect(confirmCalls == 0)
    }

    @Test func applicationShouldTerminateDuringTransferCanBeCancelled() {
        var confirmCalls = 0
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; return false },
            onEvent: { _ in }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateCancel)
        #expect(confirmCalls == 1)
        #expect(viewModel.isTransferring)
    }

    @Test func applicationShouldTerminateDuringTransferWaitsForCancellation() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { events.append("confirm"); return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        #expect(events == ["confirm"])

        viewModel.isTransferring = false
        #expect(events == ["confirm", "reply:true"])
    }

    @Test func quitWarningMakesCancelTheDefaultButton() {
        _ = NSApplication.shared
        let alert = AppDelegate.makeQuitWhileTransferringAlert()

        #expect(alert.messageText == "Transfer in Progress")
        #expect(
            alert.informativeText ==
                "Quitting will cancel the current transfer and remove the file in progress. Files already copied and verified stay on the destinations."
        )
        #expect(alert.buttons.map(\.title) == ["Cancel", "Continue"])
        #expect(alert.buttons.first?.keyEquivalent == "\r")
        #expect(alert.buttons.last?.keyEquivalent != "\r")
    }

    @Test func commandQQuitsEvenWhileSettingsSheetIsOpen() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { false },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.showingSettings = true
        delegate.setViewModel(viewModel)
        let event = makeKeyEvent(characters: "q", modifiers: .command)

        let result = delegate.handleQuitKeyEvent(event)

        #expect(result == nil)
        #expect(events == ["dismissSheets", "terminate"])
    }

    @Test func otherKeyEventsPassThroughToTheSystem() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { true },
            onEvent: { events.append($0) }
        )
        let eventsToTest = [
            makeKeyEvent(characters: "q", modifiers: []),
            makeKeyEvent(characters: "w", modifiers: .command),
            makeKeyEvent(characters: "q", modifiers: [.command, .shift]),
        ]

        for event in eventsToTest {
            #expect(delegate.handleQuitKeyEvent(event) === event)
        }
        #expect(events.isEmpty)
    }

    @Test func quitAppleEventTerminatesEvenWithSettingsOpen() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { false },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.showingSettings = true
        delegate.setViewModel(viewModel)

        delegate.handleQuitAppleEvent(.null(), withReplyEvent: .null())

        #expect(events == ["dismissSheets", "terminate"])
        #expect(!viewModel.showingSettings)
    }

    @Test func transferFinishingDuringTheWarningLetsQuitProceedImmediately() {
        var events: [String] = []
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        let delegate = makeQuitTestDelegate(
            confirm: {
                events.append("confirm")
                viewModel.isTransferring = false
                return true
            },
            onEvent: { events.append($0) }
        )
        delegate.setViewModel(viewModel)

        delegate.requestQuit()

        #expect(events == ["confirm", "dismissSheets", "terminate"])
    }

    @Test func applicationShouldTerminateProceedsWhenTransferFinishesDuringTheWarning() {
        var events: [String] = []
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        let delegate = makeQuitTestDelegate(
            confirm: {
                events.append("confirm")
                viewModel.isTransferring = false
                return true
            },
            onEvent: { events.append($0) }
        )
        delegate.setViewModel(viewModel)

        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        #expect(events == ["confirm"])
    }

    @Test func repeatedQuitRequestsWhileWaitingAreIgnored() {
        var events: [String] = []
        var confirmCalls = 0
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; events.append("confirm"); return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        delegate.requestQuit()
        delegate.requestQuit()
        #expect(confirmCalls == 1)
        #expect(events == ["confirm"])

        viewModel.isTransferring = false
        #expect(events == ["confirm", "dismissSheets", "terminate"])
    }

    @Test func applicationShouldTerminateDoesNotReconfirmWhileAQuitIsAlreadyPending() {
        var events: [String] = []
        var confirmCalls = 0
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; events.append("confirm"); return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        viewModel.isTransferring = true
        delegate.setViewModel(viewModel)

        delegate.requestQuit()
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        #expect(confirmCalls == 1)
        #expect(events == ["confirm"])

        viewModel.isTransferring = false
        #expect(events == ["confirm", "dismissSheets", "terminate"])
    }

    @Test func quitIsNotReconfirmedAfterItWasAlreadyApproved() {
        var confirmCalls = 0
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { confirmCalls += 1; return true },
            onEvent: { events.append($0) }
        )
        let viewModel = TransferViewModel(settings: AppSettings(store: InMemorySettingsStore()))
        delegate.setViewModel(viewModel)

        delegate.requestQuit()
        #expect(events == ["dismissSheets", "terminate"])

        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        #expect(confirmCalls == 0)
    }

    @Test func quitRequestsBeforeTheViewModelExistsStillTerminate() {
        var events: [String] = []
        let delegate = makeQuitTestDelegate(
            confirm: { true },
            onEvent: { events.append($0) }
        )

        delegate.requestQuit()
        #expect(events == ["dismissSheets", "terminate"])
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
    }

    @Test func dismissAttachedSheetsEndsAttachedSheets() {
        _ = NSApplication.shared
        let parent = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 150),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        parent.isReleasedWhenClosed = false
        sheet.isReleasedWhenClosed = false
        parent.beginSheet(sheet)
        #expect(parent.attachedSheet != nil)

        AppDelegate.dismissAttachedSheets()

        #expect(parent.attachedSheet == nil)
        parent.close()
        sheet.close()
    }

    @Test func onlyContinuingFromTheWarningConfirmsTheQuit() {
        #expect(AppDelegate.confirmsQuit(.alertSecondButtonReturn))
        #expect(!AppDelegate.confirmsQuit(.alertFirstButtonReturn))
        #expect(!AppDelegate.confirmsQuit(.cancel))
    }

    private func makeKeyEvent(
        characters: String,
        modifiers: NSEvent.ModifierFlags
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: 12
        )!
    }

    private func makeQuitTestDelegate(
        confirm: @escaping @MainActor () -> Bool,
        onEvent: @escaping @MainActor (String) -> Void
    ) -> AppDelegate {
        let settings = AppSettings(store: InMemorySettingsStore())
        return AppDelegate(
            settings: settings,
            statusItemFactory: FakeStatusItemFactory(),
            windowProvider: { nil },
            activateApplication: {},
            panelPresenter: FakeMenuBarPanelPresenter(),
            autoSourceSelector: FakeAutoSourceSelector(),
            confirmQuitDuringTransfer: confirm,
            terminateApplication: { onEvent("terminate") },
            replyToTermination: { onEvent("reply:\($0)") },
            dismissSheets: { onEvent("dismissSheets") }
        )
    }
}

@MainActor
private final class FakeStatusItem: MenuBarStatusItem {
    var state: MenuBarIconState = .idle
    var progressPercent: Int?
    var toolTip: String?
    var onExpand: (() -> Void)?
    var onCollapse: (() -> Void)?
    var anchorFrame: CGRect?
    var anchorWindow: AnyObject?

    func endExpandedInterface() {
        onCollapse?()
    }
}

@MainActor
private final class FakeMenuBarPanelPresenter: MenuBarPanelPresenting {
    private(set) var showCount = 0
    private(set) var hideCount = 0

    func show(anchor: CGRect?, excludingWindow: AnyObject?) {
        showCount += 1
    }

    func hide() {
        hideCount += 1
    }
}

@MainActor
private final class FakeDockProgressPresenter: DockProgressPresenting {
    private(set) var shownProgress: [Double] = []
    private(set) var clearCount = 0

    func show(progress: Double) {
        shownProgress.append(progress)
    }

    func clear() {
        clearCount += 1
    }
}

@MainActor
private final class FakeTransferNotificationPresenter: TransferNotificationPresenting {
    private(set) var completions: [TransferCompletionSummary] = []

    func notifyTransferCompleted(_ completion: TransferCompletionSummary) {
        completions.append(completion)
    }
}

@MainActor
private final class FakeStatusItemFactory: MenuBarStatusItemFactory {
    private(set) var createCount = 0
    private(set) var removeCount = 0
    private(set) var item: FakeStatusItem?

    func makeStatusItem() -> any MenuBarStatusItem {
        createCount += 1
        let item = FakeStatusItem()
        self.item = item
        return item
    }

    func removeStatusItem(_ item: any MenuBarStatusItem) {
        removeCount += 1
    }
}

@MainActor
private final class FakeAppWindow: AppWindow {
    private(set) var isVisible = false

    func makeKeyAndOrderFront(_ sender: Any?) {
        isVisible = true
    }
}
