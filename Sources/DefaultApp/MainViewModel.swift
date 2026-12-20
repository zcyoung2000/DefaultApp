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
    @Published var experimentalAutoConfirmEnabled = UserDefaults.standard.bool(forKey: "experimentalAutoConfirmEnabled") {
        didSet { UserDefaults.standard.set(experimentalAutoConfirmEnabled, forKey: "experimentalAutoConfirmEnabled") }
    }
    @Published private(set) var accessibilityPermissionGranted = ExperimentalConsentAssistant.isTrusted
    var onShowSettings: (() -> Void)?
    var selection: SidebarSelection { sidebarSelection ?? .category(.all) }
    var isLoading: Bool { appModel.isLoading || appModel.isApplying }
    private let order: [Int]
    private var cachedMatches: [SidebarSelection: [FileType]]?

    init(appModel: AppModel) {
        self.appModel = appModel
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
        AppRegistry.invalidate()
        appModel.reload()
    }
    func refresh() {
        guard !isLoading else { return }
        statusMessage = ""
        AppRegistry.invalidate()
        appModel.reload()
    }
    func openPermissionSettings() {
        ExperimentalConsentAssistant.requestPermission()
    }
    func showSettings() { onShowSettings?() }
    func refreshAccessibilityPermission() {
        accessibilityPermissionGranted = ExperimentalConsentAssistant.isTrusted
    }
    func discardChanges() {
        appModel.discardStagedChanges()
        statusMessage = ""
    }
    func applyChanges() async {
        guard !isLoading, appModel.pendingChangeCount > 0 else { return }
        statusMessage = ""
        switch await appModel.applyAll(experimentalAutoConfirm: experimentalAutoConfirmEnabled && accessibilityPermissionGranted) {
        case .success:
            statusMessage = "更改已应用到系统默认应用"
            Task { [weak self, statusMessage] in
                try? await Task.sleep(for: .seconds(4))
                if self?.statusMessage == statusMessage { self?.statusMessage = "" }
            }
        case let .failure(error):
            errorMessage = switch error as? SystemDefaultError {
            case .loadInProgress: "系统默认应用仍在读取，请稍后重试。"
            case let .systemFailure(_, message): "macOS 没有完成默认应用确认：\(message)"
            case .verificationFailed:
                "\(error.localizedDescription)。该项仍在待应用列表中，请刷新后再试。"
            default: "系统未能应用全部更改。尚未确认成功的项目仍保留在待应用列表中。"
            }
        }
    }
}
