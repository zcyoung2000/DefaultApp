import SwiftUI

@MainActor final class AppPickerModel: ObservableObject {
    @Published var query = "" { didSet { filterCandidates() } }
    @Published var showsAllApps = false { didSet { filterCandidates() } }
    @Published private(set) var candidates: [AppCandidate] = []
    @Published private(set) var isLoading = true
    @Published var selection: String?
    private(set) var currentID: String?
    var onSelect: ((AppCandidate) -> Void)?
    var onCancel: (() -> Void)?
    private var allCandidates: [AppCandidate] = []
    private var recommended = Set<String>()
    private var completed = false
    private var generation = 0
    init(currentID: String? = nil) { self.currentID = currentID }

    func beginPresentation(currentID: String?) -> Int {
        generation += 1
        completed = false
        self.currentID = currentID
        allCandidates = []
        isLoading = true
        showsAllApps = false
        query = ""
        return generation
    }
    func loadCandidates(_ apps: [AppCandidate], recommendedIDs: Set<String>, for request: Int) {
        guard request == generation, !completed else { return }
        allCandidates = apps
        recommended = Set(recommendedIDs.map { $0.lowercased() })
        if let currentID { recommended.insert(currentID.lowercased()) }
        isLoading = false
        filterCandidates()
    }
    private func filterCandidates() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        candidates = allCandidates.filter {
            (showsAllApps || recommended.contains($0.id.lowercased())) && (text.isEmpty ||
                $0.name.localizedCaseInsensitiveContains(text) || $0.id.localizedCaseInsensitiveContains(text))
        }
        if selected == nil { selection = candidates.first { $0.matchesID(currentID) }?.id ?? candidates.first?.id }
    }
    private var selected: AppCandidate? { candidates.first { $0.id == selection } }
    func confirmSelection() { if let selected { choose(selected) } }
    func choose(_ candidate: AppCandidate) {
        guard !completed, candidates.contains(where: { $0.id == candidate.id }) else { return }
        completed = true
        onSelect?(candidate)
    }
    func cancel() {
        guard !completed else { return }
        completed = true
        onCancel?()
    }
    var emptyMessage: (title: String, detail: String) {
        switch (showsAllApps, query.isEmpty) {
        case (true, true): ("未找到已安装的应用", "没有可供选择的应用。")
        case (true, false): ("没有匹配的应用", "请尝试其他应用名称或 Bundle ID。")
        case (false, true): ("未找到推荐应用", "切换到“全部应用”查看已安装的应用。")
        case (false, false): ("没有匹配的推荐应用", "请尝试其他关键词，或切换到“全部应用”。")
        }
    }
    var selectedIsCurrent: Bool { selected?.matchesID(currentID) == true }
}

struct AppPickerView: View {
    let type: FileType
    let onSelect: (AppCandidate) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = AppPickerModel()
    private enum Field { case search, list }
    @FocusState private var focus: Field?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.isLoading {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.regular)
                    Text("正在读取已安装的应用…").font(.body).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.candidates.isEmpty { emptyState }
            else { list }
            Divider()
            footer
        }
        .frame(width: 420, height: 440)
        .onExitCommand(perform: model.cancel)
        .task {
            model.onSelect = { [onSelect, dismiss] candidate in
                onSelect(candidate)
                dismiss()
            }
            model.onCancel = { [dismiss] in dismiss() }
            let generation = model.beginPresentation(currentID: type.handler?.id)
            focus = .search
            let result = await Task.detached(priority: .userInitiated) { [type] in AppRegistry.candidates(for: type) }.value
            model.loadCandidates(result.apps, recommendedIDs: result.recommendedIDs, for: generation)
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FileTypeIcon(type: type, large: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.pickerTitle).font(.headline).lineLimit(1)
                    let identifier = type.isScheme ? "协议 \(type.name)://" : type.utiIdentifier
                    Text("\(identifier) · 当前默认：\(type.handler?.name ?? "未设置")")
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    TextField("搜索应用名称或 Bundle ID", text: $model.query)
                        .textFieldStyle(.roundedBorder).focused($focus, equals: .search)
                    if !model.query.isEmpty {
                        Button { model.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(.tertiary)
                        }.buttonStyle(.plain).focusEffectDisabled().accessibilityLabel("清除搜索")
                    }
                }
                Picker("应用范围", selection: $model.showsAllApps) {
                    Text("推荐应用").tag(false)
                    Text("全部应用").tag(true)
                }.labelsHidden().pickerStyle(.segmented).focusEffectDisabled().fixedSize()
            }
        }.padding(EdgeInsets(top: 18, leading: 20, bottom: 14, trailing: 20))
    }
    private var emptyState: some View {
        ContentUnavailableView {
            Label(model.emptyMessage.title, systemImage: "magnifyingglass")
        } description: { Text(model.emptyMessage.detail) } actions: {
            HStack(spacing: 8) {
                if !model.query.isEmpty {
                    Button("清除搜索") {
                        model.query = ""
                        focus = .search
                    }.focusEffectDisabled()
                }
                if !model.showsAllApps { Button("查看全部应用") { model.showsAllApps = true }.focusEffectDisabled() }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var list: some View {
        ScrollViewReader { proxy in
            List(model.candidates, selection: $model.selection) { app in
                row(app).tag(app.id).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
            }
            .listStyle(.inset).scrollContentBackground(.hidden).focused($focus, equals: .list)
            .accessibilityLabel("候选应用，已勾选的项目为当前默认应用")
            .onKeyPress(keys: [.return, .space], phases: [.down, .repeat]) { _ in
                model.confirmSelection()
                return .handled
            }
            .onChange(of: model.selection, initial: true) { if let id = model.selection { proxy.scrollTo(id) } }
            .onChange(of: model.query) { if let id = model.selection { proxy.scrollTo(id) } }
        }.padding(.horizontal, 6).padding(.vertical, 4)
    }
    private func row(_ app: AppCandidate) -> some View {
        let current = app.matchesID(model.currentID)
        return HStack(spacing: 12) {
            AppIconView(path: app.path).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                Text(app.id).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if current {
                Label("当前默认", systemImage: "checkmark.circle.fill").font(.caption.weight(.medium))
                    .foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
        }.frame(maxWidth: .infinity, minHeight: 40, alignment: .leading).contentShape(Rectangle())
            .onTapGesture(count: 2) { model.choose(app) }.help(app.path.isEmpty ? app.id : app.path)
            .accessibilityLabel("\(app.name)\(current ? "，当前默认应用" : "")")
    }
    private var footer: some View {
        HStack {
            Text(model.isLoading ? "读取中…" : "共 \(model.candidates.count) 个应用 · 双击或按回车选择")
                .font(.callout).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Button("取消", action: model.cancel).focusEffectDisabled().keyboardShortcut(.cancelAction)
            Button(model.selectedIsCurrent ? "完成" : "暂存更改", action: model.confirmSelection)
                .buttonStyle(.borderedProminent).focusEffectDisabled().keyboardShortcut(.defaultAction)
                .disabled(model.isLoading || model.selection == nil)
        }.padding(.horizontal, 20).padding(.vertical, 13).background(.bar)
    }
}

struct AppIconView: View {
    let path: String
    @State private var image: CGImage?
    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 2).resizable() }
            else { Image(systemName: "app").resizable().foregroundStyle(.tertiary) }
        }.scaledToFit().accessibilityHidden(true).task(id: path) {
            let loaded = await AppIconCache.shared.image(for: path)
            if !Task.isCancelled { image = loaded }
        }
    }
}
