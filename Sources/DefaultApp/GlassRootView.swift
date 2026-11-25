import AppKit

/// 用 NSSplitViewController 承载左右两栏。
///
/// 按 Apple WWDC25「Build an AppKit app with the new design」的做法：
/// 侧栏用 NSSplitViewItem(sidebarWithViewController:) 创建，AppKit 会自动
/// 套上玻璃材质并处理好分隔条，不需要（也不应该）自己加 NSVisualEffectView。
final class ContentSplitController: NSSplitViewController {
    static let sidebarWidthKey = "sidebarWidth"
    private let sidebar: SidebarView
    private let content: ContentView
    private var suppressWidthSave = false
    private var widthSaveWorkItem: DispatchWorkItem?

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

        splitView.delegate = self

        // 侧栏是浮在内容上的玻璃面，靠玻璃边缘自然分界，
        // 不再画中间那条 1px 线（否则看起来像一条多余的缝）。
        splitView.dividerStyle = .thin
        // 等第一轮布局完成后再设置侧栏宽度，避免 setPosition 触发的
        // 重新布局把窗口压到最小尺寸。
        DispatchQueue.main.async { [weak self] in
            self?.restoreSidebarWidth()
        }
    }

    private func restoreSidebarWidth() {
        let saved = UserDefaults.standard.object(forKey: Self.sidebarWidthKey) as? CGFloat
        // 旧版本可能误存内容区宽度；无效值回退到默认侧栏宽度。
        let width = saved.flatMap { (180...400).contains($0) ? $0 : nil } ?? 220
        suppressWidthSave = true
        splitView.setPosition(width, ofDividerAt: 0)
        suppressWidthSave = false
    }

    private func saveSidebarWidth() {
        guard !suppressWidthSave else { return }
        // 读取逻辑分栏的实际宽度；macOS 26 的 subviews 还包含重排后的
        // 玻璃容器等内部视图，不能用其绘制顺序定位侧栏。
        let width = splitView.arrangedSubviews.first?.frame.width ?? 0
        guard width > 0 else { return }
        UserDefaults.standard.set(width, forKey: Self.sidebarWidthKey)
    }

    private func scheduleSidebarWidthSave() {
        guard !suppressWidthSave else { return }
        widthSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.saveSidebarWidth()
        }
        widthSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: workItem)
    }
}

// MARK: - 记住侧栏宽度

extension ContentSplitController {
    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        scheduleSidebarWidthSave()
    }
}
