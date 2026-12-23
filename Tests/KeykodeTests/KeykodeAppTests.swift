import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct KeykodeAppTests {
    @Test func appBuildsItsWindowScene() {
        _ = NSApplication.shared
        let app = KeykodeApp()
        let scene = app.body
        #expect(String(reflecting: type(of: scene)).contains("WindowGroup"))
    }

    @Test func appDelegateAppliesSettingsAndObservesTransferViewModel() throws {
        let application = NSApplication.shared
        let store = InMemorySettingsStore()
        let settings = AppSettings(store: store)
        settings.showMenuBarIcon = true
        let factory = FakeStatusItemFactory()
        let panelPresenter = FakeMenuBarPanelPresenter()
        let delegate = AppDelegate(
            settings: settings,
            statusItemFactory: factory,
            windowProvider: { nil },
            panelPresenter: panelPresenter
        )

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))

        #expect(application.appearance?.name == .darkAqua)
        #expect(factory.createCount == 1)

        let viewModel = TransferViewModel(settings: settings)
        delegate.setViewModel(viewModel)
        #expect(delegate.viewModel === viewModel)
        #expect(factory.createCount == 1)
        factory.item?.onExpand?()
        #expect(panelPresenter.showCount == 1)

        settings.showMenuBarIcon = false
        #expect(factory.removeCount == 1)
        #expect(panelPresenter.hideCount == 1)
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

    func orderOut(_ sender: Any?) {
        isVisible = false
    }

    func makeKeyAndOrderFront(_ sender: Any?) {
        isVisible = true
    }
}
