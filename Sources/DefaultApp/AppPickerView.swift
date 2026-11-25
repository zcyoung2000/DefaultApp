import SwiftUI

@MainActor
final class AppPickerModel: ObservableObject {
    @Published var query = "" {
        didSet { filterCandidates() }
    }
    @Published var showsAllApps = false {
        didSet { filterCandidates() }
    }
    @Published private(set) var candidates: [AppCandidate] = []
    @Published private(set) var isLoading = true
    @Published var selection: String?
    let currentID: String?
    var onSelect: ((AppCandidate) -> Void)?
    var onCancel: (() -> Void)?

    private var allCandidates: [AppCandidate] = []
    private var recommendedIDs: Set<String> = []
    private var isCompleted = false

    init(currentID: String?) {
        self.currentID = currentID
    }

    func loadCandidates(_ candidates: [AppCandidate], recommendedIDs: Set<String>) {
        guard !isCompleted else { return }
        allCandidates = candidates
        self.recommendedIDs = Set(recommendedIDs.map { $0.lowercased() })
        isLoading = false
        filterCandidates()
    }

    private func filterCandidates() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        candidates = allCandidates.filter {
            let isRecommended = recommendedIDs.contains($0.id.lowercased())
                || $0.id.lowercased() == currentID?.lowercased()
            let matchesQuery = text.isEmpty || $0.name.localizedCaseInsensitiveContains(text)
                || $0.id.localizedCaseInsensitiveContains(text)
            return (showsAllApps || isRecommended) && matchesQuery
        }
        if !candidates.contains(where: { $0.id == selection }) {
            selection = candidates.first(where: { $0.id == currentID })?.id ?? candidates.first?.id
        }
    }

    func choose(_ candidate: AppCandidate) {
        guard !isCompleted, candidates.contains(where: { $0.id == candidate.id }) else { return }
        isCompleted = true
        onSelect?(candidate)
    }

    func confirmSelection() {
        guard let candidate = candidates.first(where: { $0.id == selection }) else { return }
        choose(candidate)
    }

    func cancel() {
        guard !isCompleted else { return }
        isCompleted = true
        onCancel?()
    }
}

struct AppPickerView: View {
    let title: String
    @ObservedObject var model: AppPickerModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case search, list }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(title) · 选择默认应用")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            searchField
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

            if model.isLoading {
                placeholder("正在读取已安装的应用…", loading: true)
            } else if model.candidates.isEmpty {
                placeholder(emptyMessage)
            } else {
                candidateList
            }

            Divider()
                .padding(.horizontal, 16)
            HStack {
                Text(model.showsAllApps ? "全部应用" : "推荐应用（含当前应用）")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(model.showsAllApps ? "仅显示推荐应用" : "显示全部应用") {
                    model.showsAllApps.toggle()
                }
                .buttonStyle(.link)
                .disabled(model.isLoading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .font(.system(size: 13))
        .frame(width: 340, height: 420)
        .onAppear { focusedField = .search }
        .onExitCommand { model.cancel() }
    }

    private var emptyMessage: String {
        if model.showsAllApps {
            return model.query.isEmpty ? "未找到已安装的应用" : "没有匹配的应用"
        }
        return model.query.isEmpty
            ? "未找到推荐应用\n可点击下方显示全部应用"
            : "没有匹配的推荐应用\n可点击下方显示全部应用"
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("搜索应用名称或标识符", text: $model.query)
                .textFieldStyle(.plain)
                .accessibilityLabel("搜索已安装的应用")
                .focused($focusedField, equals: .search)
                .onSubmit { model.confirmSelection() }
                .onKeyPress(.downArrow) {
                    if !model.candidates.isEmpty { focusedField = .list }
                    return .handled
                }
            if !model.query.isEmpty {
                Button {
                    model.query = ""
                    focusedField = .search
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(.background, in: Capsule())
        .overlay { Capsule().strokeBorder(.quaternary, lineWidth: 1) }
    }

    private var candidateList: some View {
        ScrollViewReader { proxy in
            List(selection: $model.selection) {
                ForEach(model.candidates) { candidate in
                    AppPickerRow(candidate: candidate, isCurrent: candidate.id == model.currentID) {
                        model.choose(candidate)
                    }
                    .tag(candidate.id)
                    .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 36)
            .focused($focusedField, equals: .list)
            .accessibilityLabel("候选应用，勾选项为当前默认应用")
            .onKeyPress(.return) {
                model.confirmSelection()
                return .handled
            }
            .onKeyPress(.space) {
                model.confirmSelection()
                return .handled
            }
            .onChange(of: model.selection, initial: true) { _, selection in
                if let selection { proxy.scrollTo(selection) }
            }
            .onChange(of: model.query) { _, _ in
                if let selection = model.selection { proxy.scrollTo(selection) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private func placeholder(_ message: String, loading: Bool = false) -> some View {
        VStack(spacing: 10) {
            if loading { ProgressView().controlSize(.small) }
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AppPickerRow: View {
    let candidate: AppCandidate
    let isCurrent: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                AppPickerIcon(path: candidate.path)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(candidate.name).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .opacity(isCurrent ? 1 : 0)
                    .frame(width: 16)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(candidate.id)
        .accessibilityLabel("\(candidate.name)\(isCurrent ? "，当前默认应用" : "")")
    }
}

private struct AppPickerIcon: View {
    let path: String
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 2).resizable()
            } else {
                Image(systemName: "app").resizable().foregroundStyle(.tertiary)
            }
        }
        .scaledToFit()
        .task(id: path) {
            let loaded = await AppIconCache.shared.image(for: path)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }
}
