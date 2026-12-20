import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        Form {
            Section("自动确认") {
                Toggle("尝试自动确认系统弹窗", isOn: $viewModel.experimentalAutoConfirmEnabled)
                HStack {
                    Label(
                        viewModel.accessibilityPermissionGranted ? "辅助功能已授权" : "需要辅助功能权限",
                        systemImage: viewModel.accessibilityPermissionGranted ? "checkmark.circle.fill" : "exclamationmark.circle"
                    )
                    .foregroundStyle(viewModel.accessibilityPermissionGranted ? Color.green : Color.secondary)
                    Spacer()
                    if !viewModel.accessibilityPermissionGranted {
                        Button("打开系统设置…", action: viewModel.openPermissionSettings)
                    }
                }
                Text("仅处理与当前更改匹配的弹窗。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 250)
        .onAppear(perform: viewModel.refreshAccessibilityPermission)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.refreshAccessibilityPermission()
        }
    }
}

final class SettingsWindowController: NSWindowController {
    init(viewModel: MainViewModel) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 250),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "设置"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentViewController = NSHostingController(rootView: SettingsView(viewModel: viewModel))
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
