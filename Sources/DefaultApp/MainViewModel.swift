import SwiftUI

enum SidebarSelection: Hashable {
    case category(FileType.Category), schemes
    var title: String {
        if case let .category(category) = self { return category.rawValue }
        return "URL Scheme"
    }
}

@MainActor final class MainViewModel: ObservableObject {
    let appModel: AppModel
    private let dutiSetup: DutiSetup?
    private var hasStarted = false
    @Published var sidebarSelection: SidebarSelection? = .category(.all) {
        didSet { if oldValue != sidebarSelection { query = "" } }
    }
    @Published var query = "" { didSet { cachedMatches = nil } }
    @Published var isSortDescending = false
    @Published var sidebarVisibility: NavigationSplitViewVisibility = .all
    @Published var pickerRequest: FileType?
    @Published private(set) var statusMessage = ""
    @Published var errorMessage: String?
    @Published private(set) var dutiStatus: DutiStatus = .checking
    var selection: SidebarSelection { sidebarSelection ?? .category(.all) }
    var isDutiAvailable: Bool { appModel.isDutiAvailable }
    var isLoading: Bool { appModel.isLoading || dutiStatus.isBusy }
    private let order: [Int]
    private var cachedMatches: [SidebarSelection: [FileType]]?

    init(appModel: AppModel, dutiSetup: DutiSetup? = nil) {
        self.appModel = appModel
        self.dutiSetup = dutiSetup
        let rows = appModel.rows
        order = rows.indices.sorted { rows[$0].name.localizedStandardCompare(rows[$1].name) == .orderedAscending }
        appModel.onChange = { [weak self] in
            self?.cachedMatches = nil
            self?.objectWillChange.send()
        }
    }

    private var matches: [SidebarSelection: [FileType]] {
        if let cachedMatches { return cachedMatches }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var groups: [SidebarSelection: [FileType]] = [:]
        for index in order {
            var row = appModel.rows[index]
            guard text.isEmpty || row.name.localizedCaseInsensitiveContains(text) ||
                row.typeName.localizedCaseInsensitiveContains(text) ||
                row.handler?.name.localizedCaseInsensitiveContains(text) == true else { continue }
            if row.isScheme {
                row.hasLoadError = !row.isLoaded && appModel.lastLoadError != nil && !appModel.isLoading
                groups[.schemes, default: []].append(row)
            } else {
                groups[.category(.all), default: []].append(row)
                groups[.category(row.category), default: []].append(row)
            }
        }
        cachedMatches = groups
        return groups
    }
    var sortedVisibleRows: [FileType] {
        let rows = matches[selection] ?? []
        return isSortDescending ? rows.reversed() : rows
    }
    var sidebarCounts: [FileType.Category: Int] {
        Dictionary(uniqueKeysWithValues: FileType.Category.allCases.map { ($0, matches[.category($0)]?.count ?? 0) })
    }
    var schemeCount: Int { matches[.schemes]?.count ?? 0 }
    func toggleSortOrder() { isSortDescending.toggle() }
    func toggleSidebar() {
        withAnimation(.snappy(duration: 0.2)) { sidebarVisibility = sidebarVisibility == .all ? .detailOnly : .all }
    }
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        updateDuti(install: false)
    }
    func refresh() { if !isLoading { updateDuti(install: false) } }
    func installDuti() { if !isLoading && !isDutiAvailable { updateDuti(install: true) } }
    private func updateDuti(install: Bool) {
        statusMessage = ""
        dutiStatus = install ? .installing : .checking
        Task {
            let setup = dutiSetup ?? DutiSetup()
            dutiStatus = await Task.detached(priority: .userInitiated) {
                AppRegistry.invalidate()
                return install ? setup.install() : setup.inspect()
            }.value
            if case let .ready(binary, _) = dutiStatus { appModel.useDuti(at: binary, useSystemSchemes: dutiSetup == nil) }
            else { appModel.useDuti(at: nil, useSystemSchemes: false) }
        }
    }
    func discardChanges() {
        appModel.discardStagedChanges()
        statusMessage = ""
    }
    func applyChanges() {
        switch appModel.applyAll() {
        case .success:
            statusMessage = "更改已应用到系统默认应用"
            Task { [weak self, statusMessage] in
                try? await Task.sleep(for: .seconds(4))
                if self?.statusMessage == statusMessage { self?.statusMessage = "" }
            }
        case let .failure(error):
            errorMessage = switch error as? DutiError {
            case .missingBinary: "请刷新列表以重新检测 duti，然后按提示安装。"
            case .loadInProgress: "系统默认应用仍在读取，请稍后重试。"
            case .verificationFailed: "系统没有确认部分更改。未成功的项目仍保留在待应用列表中。"
            default: "系统未能应用全部更改。尚未确认成功的项目仍保留在待应用列表中。"
            }
        }
    }
}
