import AppKit
import SwiftUI

final class MainWindowController: NSWindowController {
    private let viewModel = MainViewModel(appModel: AppModel())
    private var settingsWindowController: SettingsWindowController?
    private static let initialSize = NSSize(width: 1040, height: 680)

    init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "默认应用"
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 820, height: 540)
        window.setContentSize(Self.initialSize)
        super.init(window: window)
        viewModel.onShowSettings = { [weak self] in self?.showSettings() }
        window.contentViewController = NSHostingController(rootView: MainRootView(viewModel: viewModel))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @MainActor func show() {
        if let visible = NSScreen.screens.first?.visibleFrame {
            let width = min(Self.initialSize.width, visible.width), height = min(Self.initialSize.height, visible.height)
            let frame = NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
            window?.setFrame(frame, display: false)
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
    }

    func toggleSidebar() { viewModel.toggleSidebar() }

    func showSettings() {
        viewModel.refreshAccessibilityPermission()
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(viewModel: viewModel)
        }
        settingsWindowController?.show()
    }
}
