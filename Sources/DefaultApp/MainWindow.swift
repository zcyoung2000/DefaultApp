import AppKit

final class MainWindowController: NSWindowController {
    private let model = AppModel()
    private let sidebar = SidebarView()
    private let content = ContentView()
    private var originalTrafficLightOrigins: [NSPoint]?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1040, height: 680),
            // .titled 保留红绿灯；.fullSizeContentView 让侧栏玻璃铺到窗口顶端。
            // 不设 isOpaque=false / backgroundColor=.clear —— 那会废掉系统侧栏材质。
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "默认应用"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbar = nil
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(width: 820, height: 520)
        window.setContentSize(NSSize(width: 1040, height: 680))

        super.init(window: window)

        let split = ContentSplitController(sidebar: sidebar, content: content)
        // 使用原生控制器层级，让 NSSplitViewController 管理布局和分隔条。
        // 挂载后再设置初始尺寸，避免初始 fittingSize 改变窗口大小。
        window.contentViewController = split
        window.setContentSize(NSSize(width: 1040, height: 680))

        sidebar.selectionChanged = { [weak content] category in
            content?.select(category: category)
        }
        sidebar.schemeSelected = { [weak content] in
            content?.showSchemes()
        }
        content.configure(model: model)
        model.reload()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @MainActor
    func show() {
        // 明确落在主屏（screens.first，不是鼠标所在的 NSScreen.main）中央，
        // 避免 center() 把窗口丢到副屏。
        if let screen = NSScreen.screens.first {
            let visible = screen.visibleFrame
            let size = NSSize(
                width: min(1040, visible.width),
                height: min(680, visible.height)
            )
            let origin = NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.midY - size.height / 2
            )
            window?.setFrame(NSRect(origin: origin, size: size), display: false)
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
        if let window {
            positionTrafficLights(in: window)
        }
        // 玻璃材质和列表图标都依赖窗口上屏，等一帧后再渲染。
        DispatchQueue.main.async { [weak self] in
            self?.content.renderIfNeeded()
        }
    }

    private func positionTrafficLights(in window: NSWindow) {
        let types: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        let buttons = types.compactMap { window.standardWindowButton($0) }
        guard buttons.count == types.count else { return }

        let origins = originalTrafficLightOrigins ?? buttons.map(\.frame.origin)
        originalTrafficLightOrigins = origins

        // 按参考窗口增加左、上留白，并略微拉开按钮间距。
        for (index, button) in buttons.enumerated() {
            let origin = origins[index]
            button.setFrameOrigin(NSPoint(
                x: origin.x + 12 + CGFloat(index) * 2.5,
                y: origin.y - 12
            ))
        }
    }

}
