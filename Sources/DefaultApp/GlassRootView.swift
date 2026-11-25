import AppKit

/// 用 NSSplitViewController 承载左右两栏。
///
/// 按 Apple WWDC25「Build an AppKit app with the new design」的做法：
/// 侧栏用 NSSplitViewItem(sidebarWithViewController:) 创建，AppKit 会自动
/// 套上玻璃材质并处理好分隔条，不需要（也不应该）自己加 NSVisualEffectView。
final class ContentSplitController: NSSplitViewController {
    private let sidebar: SidebarView
    private let content: ContentView

    init(sidebar: SidebarView, content: ContentView) {
        self.sidebar = sidebar
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let sidebarHost = NSViewController()
        sidebarHost.view = sidebar
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarHost)
        sidebarItem.canCollapse = false
        sidebarItem.minimumThickness = 180
        sidebarItem.maximumThickness = 400
        // 高于内容区的 250、低于分隔条拖动的 490：窗口缩放时保持
        // 侧栏宽度，同时允许用户拖动分隔条调整它。
        sidebarItem.holdingPriority = NSLayoutConstraint.Priority(260)
        sidebarItem.allowsFullHeightLayout = true
        addSplitViewItem(sidebarItem)

        let contentHost = NSViewController()
        contentHost.view = content
        let contentItem = NSSplitViewItem(viewController: contentHost)
        // 内容区的最小宽度由自身约束决定，不要硬设过大值，
        // 否则 AppKit 会把它当成窗口的最小尺寸。
        contentItem.minimumThickness = 320
        contentItem.holdingPriority = .defaultLow
        addSplitViewItem(contentItem)

        // 侧栏是浮在内容上的玻璃面，靠玻璃边缘自然分界，
        // 不再画中间那条 1px 线（否则看起来像一条多余的缝）。
        splitView.dividerStyle = .thin
        // 分隔条拖动、布局和宽度记忆全部由 AppKit 管理。
        // 不再手动设置分隔条位置，也不接管原生 delegate 的布局回调。
        splitView.autosaveName = "MainWindowSplitView"
    }
}
