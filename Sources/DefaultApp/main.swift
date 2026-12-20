import AppKit

let appDelegate = AppDelegate()

@main struct DefaultApp {
    static func main() {
        let app = NSApplication.shared
        app.delegate = appDelegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: MainWindowController?
    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        windowController = MainWindowController()
        windowController?.show()
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    @objc private func toggleSidebar(_ sender: Any?) { windowController?.toggleSidebar() }
    @objc private func showSettings(_ sender: Any?) { windowController?.showSettings() }

    private func installMainMenu() {
        let main = NSMenu()
        let app = main.submenu("默认应用")
        app.addItem(withTitle: "关于默认应用", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        let settings = app.addItem(withTitle: "设置…", action: #selector(showSettings(_:)), keyEquivalent: ",")
        settings.keyEquivalentModifierMask = [.command]
        settings.target = self
        app.addItem(.separator())
        NSApp.servicesMenu = app.submenu("服务")
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏默认应用", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.option, .command]
        app.addItem(withTitle: "全部显示", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "退出默认应用", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = main.submenu("编辑")
        edit.addItem(withTitle: "撤销", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        edit.addItem(withTitle: "重做", action: NSSelectorFromString("redo:"), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.shift, .command]
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let sidebar = main.submenu("显示").addItem(withTitle: "切换侧边栏", action: #selector(toggleSidebar(_:)), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.command, .option]
        sidebar.target = self

        let window = main.submenu("窗口")
        window.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(.separator())
        window.addItem(withTitle: "前置全部窗口", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window
        NSApp.mainMenu = main
    }
}

private extension NSMenu {
    func submenu(_ title: String) -> NSMenu {
        let menu = NSMenu(title: title)
        addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
        return menu
    }
}
