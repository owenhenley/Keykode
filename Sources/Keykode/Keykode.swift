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
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    openSettingsWindow(for: viewModel)
                }
                .keyboardShortcut(",", modifiers: .command)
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
    func orderOut(_ sender: Any?)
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
    var cancellables = Set<AnyCancellable>()
    private lazy var menuBarController = MenuBarController(
        factory: statusItemFactory,
        onActivate: { [weak self] in self?.toggleWindow() }
    )

    override convenience init() {
        self.init(settings: .shared, statusItemFactory: AppKitMenuBarStatusItemFactory())
    }

    init(
        settings: AppSettings,
        statusItemFactory: any MenuBarStatusItemFactory,
        windowProvider: @escaping () -> (any AppWindow)? = { NSApp.windows.first },
        activateApplication: @escaping () -> Void = { NSApp.activate(ignoringOtherApps: true) }
    ) {
        self.settings = settings
        self.statusItemFactory = statusItemFactory
        self.windowProvider = windowProvider
        self.activateApplication = activateApplication
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Force dark mode
        NSApp.appearance = NSAppearance(named: .darkAqua)

        // Create menu bar item if enabled
        if settings.showMenuBarIcon {
            menuBarController.setEnabled(true)
        }
    }

    func setViewModel(_ viewModel: TransferViewModel) {
        self.viewModel = viewModel

        // Observe transfer progress changes
        viewModel.$transferProgress
            .sink { [weak self, weak viewModel] progress in
                self?.menuBarController.updateProgress(
                    progress,
                    destinationCount: viewModel?.destinationDrives.count ?? 0
                )
            }
            .store(in: &cancellables)

        // Observe isTransferring to reset when done
        viewModel.$isTransferring
            .sink { [weak self] isTransferring in
                if !isTransferring {
                    self?.menuBarController.reset()
                }
            }
            .store(in: &cancellables)

        // Observe menu bar setting
        settings.$showMenuBarIcon
            .sink { [weak self] showIcon in
                self?.menuBarController.setEnabled(showIcon)
            }
            .store(in: &cancellables)
    }

    @objc func toggleWindow() {
        if let window = windowProvider() {
            if window.isVisible {
                window.orderOut(nil)
            } else {
                window.makeKeyAndOrderFront(nil)
                activateApplication()
            }
        }
    }
}
