import SwiftUI
import UniformTypeIdentifiers

struct FileTypeIcon: View {
    let type: FileType
    var large = false
    var body: some View {
        let size: CGFloat = large ? 32 : 22
        Group {
            if type.isScheme {
                ZStack {
                    RoundedRectangle(cornerRadius: large ? 8 : 5, style: .continuous).fill(Color.accentColor.opacity(0.12))
                    Image(systemName: "link").font(.system(size: large ? 15 : 11.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            } else {
                Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: type.name) ?? .data))
                    .resizable().scaledToFit()
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct Columns {
    let name, description, handler: CGFloat
    static let padding: CGFloat = 20, gap: CGFloat = 16
    init(_ width: CGFloat) {
        let available = max(width - 2 * (Self.padding + Self.gap), 420)
        name = min(max(floor(available * 0.22), 130), 175)
        description = min(max(floor(available * 0.38), 190), 360)
        handler = max(available - name - description, 160)
    }
    func layout(_ first: some View, _ second: some View, _ third: some View) -> some View {
        HStack(spacing: Self.gap) {
            first.frame(width: name, alignment: .leading)
            second.frame(width: description, alignment: .leading)
            third.frame(width: handler, alignment: .leading)
        }.padding(.horizontal, Self.padding)
    }
}

struct FileTypeTableView: View {
    @ObservedObject var viewModel: MainViewModel
    var body: some View {
        GeometryReader { geometry in
            let columns = Columns(geometry.size.width)
            let rows = viewModel.sortedVisibleRows
            Group {
                if rows.isEmpty {
                    ContentUnavailableView {
                        Label("没有匹配的类型", systemImage: "magnifyingglass")
                    } description: { Text("请尝试其他扩展名、类型名称或应用名称。") } actions: {
                        if !viewModel.query.isEmpty { Button("清除搜索") { viewModel.query = "" }.focusEffectDisabled() }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { type in row(type, columns) }
                        }.padding(.bottom, 12)
                    }.scrollIndicators(.visible).scrollEdgeEffectStyle(.hard, for: .top)
                }
            }.safeAreaBar(edge: .top, spacing: 0) {
                columns.layout(sortButton, Text("类型"), Text("默认打开应用"))
                    .font(.callout.weight(.semibold)).foregroundStyle(.secondary).frame(height: 30)
                    .accessibilityElement(children: .contain).accessibilityLabel("文件类型列表表头")
            }.background(Color(nsColor: .textBackgroundColor))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var sortButton: some View {
        Button(action: viewModel.toggleSortOrder) {
            HStack(spacing: 4) {
                Text(viewModel.selection == .schemes ? "协议" : "扩展名")
                Image(systemName: viewModel.isSortDescending ? "chevron.down" : "chevron.up")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false).focusEffectDisabled().help("点击切换升序或降序排列")
            .accessibilityLabel("按扩展名排序，\(viewModel.isSortDescending ? "降序" : "升序")")
    }
    private func row(_ type: FileType, _ columns: Columns) -> some View {
        let staged = viewModel.appModel.isStaged(type)
        let handler = type.handler?.name ?? (type.hasLoadError ? "读取失败" : "未设置")
        let choose = { if !viewModel.isLoading { viewModel.pickerRequest = type } }
        let name = HStack(spacing: 10) {
            FileTypeIcon(type: type)
            Text(type.label).font(.body.weight(.semibold).monospaced()).foregroundStyle(.primary).lineLimit(1)
        }
        let description = Text(type.displayName).font(.body).foregroundStyle(.secondary).lineLimit(1).help(type.displayName)
        return columns.layout(name, description, handlerButton(type, staged: staged, choose: choose))
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()).focusable(false).focusEffectDisabled()
            .onTapGesture(count: 2, perform: choose).contextMenu { Button("选择默认打开应用…", action: choose) }
            .overlay(alignment: .bottom) { Divider().opacity(0.55).padding(.horizontal, Columns.padding) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(type.label)，当前默认应用 \(handler)\(staged ? "，更改尚未应用" : "")")
    }
    private func handlerButton(_ type: FileType, staged: Bool, choose: @escaping () -> Void) -> some View {
        let title = type.handler?.name ?? (type.hasLoadError ? "读取失败" : type.isLoaded ? "未设置" : "读取中…")
        let presented = Binding(get: { viewModel.pickerRequest?.id == type.id }, set: { visible in
            if !visible, viewModel.pickerRequest?.id == type.id { viewModel.pickerRequest = nil }
        })
        return Button(action: choose) {
            HStack(spacing: 8) {
                handlerIcon(type).frame(width: 20, height: 20)
                Text(title).font(.body.weight(staged ? .medium : .regular))
                    .foregroundStyle(type.handler == nil ? .secondary : .primary).lineLimit(1)
                if staged {
                    Text("待应用").font(.caption.weight(.medium)).foregroundStyle(.orange)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.orange.opacity(0.14), in: Capsule())
                        .help("更改尚未应用")
                }
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }.buttonStyle(.bordered).controlSize(.small).focusEffectDisabled().disabled(viewModel.isLoading)
            .help(viewModel.isLoading ? "正在读取当前默认应用" : "点击选择默认打开应用")
            .accessibilityLabel("\(type.label) 的默认打开应用").accessibilityValue(title)
            .popover(isPresented: presented, attachmentAnchor: .rect(.bounds), arrowEdge: .leading) {
                if let request = viewModel.pickerRequest, request.id == type.id {
                    AppPickerView(type: request) { viewModel.appModel.stage(handler: $0, for: request) }.id(request.id)
                }
            }
    }
    @ViewBuilder private func handlerIcon(_ type: FileType) -> some View {
        if let handler = type.handler, !handler.path.isEmpty { AppIconView(path: handler.path) }
        else if type.hasLoadError { Image(systemName: "exclamationmark.circle").font(.system(size: 14)).foregroundStyle(.orange) }
        else if type.isLoaded { Image(systemName: "questionmark.circle").font(.system(size: 14)).foregroundStyle(.secondary) }
        else { ProgressView().controlSize(.small) }
    }
}
