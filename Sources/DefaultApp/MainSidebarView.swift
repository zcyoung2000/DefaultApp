import SwiftUI

struct MainSidebarView: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var showDetails = false
    var body: some View {
        let counts = viewModel.sidebarCounts
        List(selection: $viewModel.sidebarSelection) {
            Section("文件类型") {
                ForEach(FileType.Category.allCases) { category in
                    row(.category(category), category.symbolName, counts[category, default: 0])
                }
            }
            Section("网络协议") { row(.schemes, "link", viewModel.schemeCount) }
        }.listStyle(.sidebar).safeAreaInset(edge: .bottom, spacing: 0) { statusButton }
    }
    private func row(_ selection: SidebarSelection, _ symbol: String, _ count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).symbolRenderingMode(.hierarchical).font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            Text(selection.title).font(.system(size: 13.5)).lineLimit(1)
            Spacer(minLength: 6)
            if count > 0 || selection == .category(.all) {
                Text(count, format: .number).font(.system(size: 12)).foregroundStyle(.tertiary).monospacedDigit()
            }
        }.padding(.vertical, 2).tag(selection).accessibilityElement(children: .combine)
    }
    private var statusButton: some View {
        let status = viewModel.dutiStatus
        return Button { showDetails.toggle() } label: {
            HStack(spacing: 8) {
                if status.isBusy { ProgressView().controlSize(.mini) }
                else if case .ready = status { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                else { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                Text("duti").fontWeight(.medium)
                Spacer()
                Text(status.title).foregroundStyle(.secondary)
                Image(systemName: "info.circle").foregroundStyle(.secondary)
            }.font(.callout).contentShape(Rectangle())
        }.buttonStyle(.plain).help("查看本机 duti 状态")
        .popover(isPresented: $showDetails, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 10) {
                Text("duti · \(status.title)").font(.headline)
                if case let .ready(binary, version) = status {
                    if let version { Text("版本 \(version)") }
                    Text(binary.path).font(.callout.monospaced()).textSelection(.enabled)
                } else if case let .unavailable(reason) = status { Text(reason).textSelection(.enabled) }
                else if status == .missing { Text("在主窗口中点按「一键安装」即可使用。") }
                Divider()
                Button("重新检测", action: viewModel.refresh).disabled(viewModel.isLoading)
            }.padding(16).frame(width: 280, alignment: .leading)
        }.padding(.horizontal, 18).padding(.vertical, 14)
    }
}
