import SwiftUI

struct MainDetailView: View {
    @ObservedObject var viewModel: MainViewModel
    private var model: AppModel { viewModel.appModel }
    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isDutiAvailable {
                FileTypeTableView(viewModel: viewModel)
                if viewModel.isLoading || model.lastLoadError != nil || !viewModel.statusMessage.isEmpty { footer }
            } else { setup.frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor).ignoresSafeArea(.container, edges: .top))
        .navigationTitle(viewModel.selection.title)
        .searchable(text: $viewModel.query, placement: .toolbar, prompt: "扩展名、类型或应用")
        .toolbar {
            if model.pendingChangeCount > 0 && viewModel.isDutiAvailable {
                ToolbarItem(placement: .primaryAction) {
                    Button("撤销", action: viewModel.discardChanges).focusEffectDisabled()
                        .disabled(viewModel.isLoading).help("撤销所有尚未应用的更改")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: viewModel.applyChanges) {
                        Label("应用 \(model.pendingChangeCount) 项", systemImage: "checkmark").labelStyle(.titleAndIcon)
                    }.buttonStyle(.borderedProminent).focusEffectDisabled().keyboardShortcut(.return, modifiers: .command)
                        .disabled(viewModel.isLoading).help("将暂存的更改写入系统默认应用 (⌘↩)")
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: viewModel.refresh) {
                    if viewModel.isLoading { ProgressView().controlSize(.small).frame(width: 16, height: 16) }
                    else { Label("刷新", systemImage: "arrow.clockwise") }
                }.disabled(viewModel.isLoading).focusEffectDisabled()
                    .help("重新检测 duti 并读取系统默认应用").accessibilityLabel("刷新")
            }
        }
    }
    @ViewBuilder private var setup: some View {
        let status = viewModel.dutiStatus
        if status.isBusy { ProgressView("\(status.title) duti…") }
        else {
            ContentUnavailableView {
                Label(status == .missing ? "需要安装 duti" : "duti 不可用", systemImage: "arrow.down.circle")
            } description: {
                if case let .unavailable(reason) = status { Text(reason).textSelection(.enabled) }
                else { Text("默认应用需要 duti 来读取和更改打开方式。\n可离线安装到当前用户目录，无需管理员权限。") }
            } actions: {
                Button(status == .missing ? "一键安装" : "重新安装", action: viewModel.installDuti).buttonStyle(.borderedProminent)
                Button("重新检测", action: viewModel.refresh)
            }
        }
    }
    private var footer: some View {
        HStack(spacing: 8) {
            if viewModel.isLoading {
                ProgressView().controlSize(.small)
                Text("正在读取系统默认应用…").foregroundStyle(.secondary)
            } else if model.lastLoadError != nil {
                Label("部分默认应用读取失败", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else { Label(viewModel.statusMessage, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            Spacer(minLength: 0)
        }.font(.system(size: 11.5)).padding(.horizontal, 20).frame(height: 30)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.6)).overlay(alignment: .top) { Divider() }
    }
}
