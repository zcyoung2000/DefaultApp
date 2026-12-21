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
        if selected == nil {
            selection = candidates.first { $0.matchesID(currentID) }?.id ?? candidates.first?.id
        }
    }

    private var selected: AppCandidate? { candidates.first { $0.id == selection } }

    func moveSelection(by delta: Int) {
        guard !candidates.isEmpty else { return }
        guard let currentIndex = candidates.firstIndex(where: { $0.id == selection }) else {
            selection = candidates.first?.id
            return
        }
        let nextIndex = min(max(currentIndex + delta, 0), candidates.count - 1)
        selection = candidates[nextIndex].id
    }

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
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var model = AppPickerModel()
    @State private var hoveredID: String?
    @FocusState private var isSearchFocused: Bool

    private var popoverHeight: CGFloat {
        if model.isLoading { return 300 }
        guard !model.candidates.isEmpty else { return 310 }
        return min(464, max(316, 174 + CGFloat(model.candidates.count) * 50))
    }

    private var candidateCountText: String {
        if model.isLoading { return "正在加载…" }
        let scope = model.showsAllApps ? "全部" : "推荐"
        return "\(model.candidates.count) 个\(scope)应用"
    }

    var body: some View {
        VStack(spacing: 0) {
            popoverHeader
            searchField
            contentArea
            footer
        }
        .frame(width: 416, height: popoverHeight)
        .onExitCommand(perform: model.cancel)
        .onKeyPress(.upArrow) {
            model.moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            model.moveSelection(by: 1)
            return .handled
        }
        .onChange(of: model.showsAllApps) { hoveredID = nil }
        .onChange(of: model.query) { hoveredID = nil }
        .task {
            model.onSelect = { [onSelect, dismiss] candidate in
                onSelect(candidate)
                dismiss()
            }
            model.onCancel = { [dismiss] in dismiss() }
            let generation = model.beginPresentation(currentID: type.handler?.id)
            isSearchFocused = true
            let result = await Task.detached(priority: .userInitiated) { [type] in AppRegistry.candidates(for: type) }.value
            model.loadCandidates(result.apps, recommendedIDs: result.recommendedIDs, for: generation)
        }
    }

    private var popoverHeader: some View {
        HStack(spacing: 10) {
            FileTypeBadgeView(type: type, size: 28)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(type.label)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(type.displayName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Picker("应用范围", selection: $model.showsAllApps) {
                Text("推荐").tag(false)
                Text("全部").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .focusEffectDisabled()
            .frame(width: 108)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let fill: Color = if isSearchFocused {
            colorScheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.85)
        } else {
            colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045)
        }
        let border: Color = isSearchFocused
            ? Color.accentColor.opacity(0.45)
            : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09)

        return HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("搜索应用名称或 Bundle ID", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isSearchFocused)
                .onSubmit { model.confirmSelection() }
                .onKeyPress(.upArrow) {
                    model.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    model.moveSelection(by: 1)
                    return .handled
                }
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(fill, in: shape)
        .overlay { shape.strokeBorder(border, lineWidth: isSearchFocused ? 1 : 0.75) }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    @ViewBuilder private var contentArea: some View {
        if model.isLoading {
            VStack(spacing: 10) {
                ProgressView().controlSize(.regular)
                Text("正在读取已安装的应用…")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.candidates.isEmpty {
            emptyState
        } else {
            candidateList
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(model.emptyMessage.title, systemImage: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
        } description: {
            Text(model.emptyMessage.detail)
                .font(.system(size: 12))
        } actions: {
            HStack(spacing: 8) {
                if !model.query.isEmpty {
                    Button("清除搜索") {
                        model.query = ""
                        isSearchFocused = true
                    }
                    .controlSize(.small)
                    .focusEffectDisabled()
                }
                if !model.showsAllApps {
                    Button("查看全部应用") { model.showsAllApps = true }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                        .focusEffectDisabled()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var candidateList: some View {
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let cardFill: Color = colorScheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.78)
        let cardBorder: Color = colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.075)

        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(model.candidates) { app in
                        candidateRow(app)
                            .id(app.id)
                    }
                }
                .padding(4)
            }
            .scrollIndicators(.visible)
            .background(cardFill, in: cardShape)
            .clipShape(cardShape)
            .overlay { cardShape.strokeBorder(cardBorder, lineWidth: 0.75) }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .accessibilityLabel("候选应用，已勾选的项目为当前默认应用")
            .onChange(of: model.selection, initial: true) {
                if let id = model.selection {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
            .onChange(of: model.query) {
                if let id = model.selection {
                    proxy.scrollTo(id, anchor: .top)
                }
            }
        }
    }

    private func candidateRow(_ app: AppCandidate) -> some View {
        let isCurrent = app.matchesID(model.currentID)
        let isSelected = model.selection == app.id
        let isHovered = hoveredID == app.id
        let rowShape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        let rowFill: Color = if isSelected {
            Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.11)
        } else if isHovered {
            Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045)
        } else {
            .clear
        }

        let rowBorder: Color = isSelected
            ? Color.accentColor.opacity(colorScheme == .dark ? 0.45 : 0.30)
            : .clear

        return HStack(spacing: 11) {
            AppIconView(path: app.path)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(app.name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(app.id)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            if isCurrent {
                Text("当前默认")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), in: Capsule())
            }

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .background(rowFill, in: rowShape)
        .overlay { rowShape.strokeBorder(rowBorder, lineWidth: 0.75) }
        .contentShape(rowShape)
        .onHover { hovering in
            if hovering {
                hoveredID = app.id
            } else if hoveredID == app.id {
                hoveredID = nil
            }
        }
        .onTapGesture { model.selection = app.id }
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.choose(app) })
        .help(app.path.isEmpty ? app.id : app.path)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(app.name)\(isCurrent ? "，当前默认应用" : "")\(isSelected ? "，已选中" : "")")
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(candidateCountText)
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
            Spacer(minLength: 8)
            Button("取消", action: model.cancel)
                .focusEffectDisabled()
                .keyboardShortcut(.cancelAction)
            Button(model.selectedIsCurrent ? "完成" : "暂存更改", action: model.confirmSelection)
                .buttonStyle(.borderedProminent)
                .focusEffectDisabled()
                .keyboardShortcut(.defaultAction)
                .disabled(model.isLoading || model.selection == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Divider().opacity(0.5) }
    }
}

struct AppIconView: View {
    let path: String
    @State private var image: CGImage?
    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 2)
                    .interpolation(.high)
                    .antialiased(true)
                    .resizable()
            } else {
                Image(systemName: "app").resizable().foregroundStyle(.tertiary)
            }
        }.scaledToFit().accessibilityHidden(true).task(id: path) {
            let loaded = await AppIconCache.shared.image(for: path)
            if !Task.isCancelled { image = loaded }
        }
    }
}
