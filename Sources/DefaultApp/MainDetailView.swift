import SwiftUI

struct MainDetailView: View {
    @ObservedObject var viewModel: MainViewModel
    private var model: AppModel { viewModel.appModel }
    var body: some View {
        VStack(spacing: 0) {
            FileTypeTableView(viewModel: viewModel)
            if viewModel.isLoading || model.lastLoadError != nil || !viewModel.statusMessage.isEmpty { footer }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor).ignoresSafeArea(.container, edges: .top))
        .navigationTitle(viewModel.selection.title)
        .searchable(text: $viewModel.query, placement: .toolbar, prompt: "扩展名、类型或应用")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: viewModel.showSettings) { Image(systemName: "gearshape") }
                    .focusEffectDisabled().help("设置").accessibilityLabel("设置")
            }
            if model.pendingChangeCount > 0 {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: viewModel.discardChanges) { Image(systemName: "arrow.uturn.backward") }
                        .focusEffectDisabled().disabled(viewModel.isLoading)
                        .help("撤销所有尚未应用的更改").accessibilityLabel("撤销")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await viewModel.applyChanges() } } label: {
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
                    .help("重新读取系统默认应用").accessibilityLabel("刷新")
            }
        }
    }
    private var footer: some View {
        HStack(spacing: 8) {
            if viewModel.isLoading {
                ProgressView().controlSize(.small)
                Text(model.isApplying ? "正在应用并确认更改…" : "正在读取系统默认应用…").foregroundStyle(.secondary)
            } else if model.lastLoadError != nil {
                Label("部分默认应用读取失败", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else { Label(viewModel.statusMessage, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            Spacer(minLength: 0)
        }.font(.system(size: 11.5)).padding(.horizontal, 20).frame(height: 30)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.6)).overlay(alignment: .top) { Divider() }
    }
}
