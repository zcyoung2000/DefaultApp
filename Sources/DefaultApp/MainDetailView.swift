import SwiftUI

struct MainDetailView: View {
    @ObservedObject var viewModel: MainViewModel
    @Environment(\.colorScheme) private var colorScheme
    private var model: AppModel { viewModel.appModel }

    private var canvasBackground: Color {
        colorScheme == .dark
            ? Color(nsColor: .windowBackgroundColor)
            : Color(red: 0.961, green: 0.961, blue: 0.969)
    }

    private var navigationSubtitle: String {
        let count = viewModel.sortedVisibleRows.count
        let base: String
        if !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            base = "找到 \(count) 项"
        } else if viewModel.selection == .schemes {
            base = "\(count) 个网络协议"
        } else {
            base = "\(count) 个文件类型"
        }
        if model.pendingChangeCount > 0 {
            return "\(base) · \(model.pendingChangeCount) 项待应用"
        }
        return base
    }

    var body: some View {
        VStack(spacing: 0) {
            FileTypeTableView(viewModel: viewModel)
            if viewModel.isLoading || model.lastLoadError != nil || !viewModel.statusMessage.isEmpty { footer }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(canvasBackground.ignoresSafeArea(.container, edges: .top))
        .navigationTitle(viewModel.selection.title)
        .navigationSubtitle(navigationSubtitle)
        .searchable(text: $viewModel.query, placement: .toolbar, prompt: "扩展名、类型或应用")
        .toolbar {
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
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                Button(action: viewModel.showSettings) { Image(systemName: "gearshape") }
                    .focusEffectDisabled().help("设置").accessibilityLabel("设置")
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
            } else {
                Label(viewModel.statusMessage, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11.5))
        .padding(.horizontal, 24)
        .frame(height: 30)
        .background(.bar)
        .overlay(alignment: .top) { Divider().opacity(0.6) }
    }
}
