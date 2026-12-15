import Foundation

@MainActor final class AppModel {
    private(set) var rows = AppCatalog.fileTypes() + AppCatalog.schemes.map {
        FileType(name: $0, utiIdentifier: "", typeName: "URL Scheme", category: .all)
    }
    var fileTypes: [FileType] { Array(rows.dropLast(AppCatalog.schemes.count)) }
    var schemes: [FileType] { Array(rows.suffix(AppCatalog.schemes.count)) }
    private(set) var lastLoadError: Error?
    private(set) var isLoading = false
    private(set) var isApplying = false
    var onChange: (() -> Void)?
    private let systemDefaults: SystemDefaultClient
    private var staged = Set<String>()
    private var originalIDs: [String: String] = [:]
    private var generation = 0
    var pendingChangeCount: Int { staged.count }
    func isStaged(_ type: FileType) -> Bool { staged.contains(type.id) }
    func isSchemeStaged(_ name: String) -> Bool { staged.contains("scheme:" + name) }
    init(systemDefaults: SystemDefaultClient = SystemDefaultClient()) { self.systemDefaults = systemDefaults }

    func reload() {
        guard !isApplying else { return }
        generation &+= 1
        isLoading = true
        onChange?()
        Task { [generation, systemDefaults, rows] in
            let results = await Task.detached(priority: .userInitiated) {
                systemDefaults.readAll(rows)
            }.value
            guard generation == self.generation else { return }
            lastLoadError = nil
            for (index, result) in results.enumerated() {
                let id = rows[index].id
                do {
                    let handler = try result.get()
                    originalIDs[id] = handler?.id
                    if let handler, handler.matchesID(self.rows[index].handler?.id) { staged.remove(id) }
                    if !staged.contains(id) { self.rows[index].handler = handler }
                    self.rows[index].isLoaded = true
                    self.rows[index].hasLoadError = false
                } catch {
                    lastLoadError = lastLoadError ?? error
                    originalIDs[id] = nil
                    if !staged.contains(id) { self.rows[index].handler = nil }
                    self.rows[index].isLoaded = false
                    self.rows[index].hasLoadError = true
                }
            }
            isLoading = false
            onChange?()
        }
    }

    func stageScheme(handler: AppCandidate, scheme: String) { stage(handler, id: "scheme:" + scheme) }
    func stage(handler: AppCandidate, for type: FileType) { stage(handler, id: type.id) }
    private func stage(_ handler: AppCandidate, id: String) {
        guard !isApplying, let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let pending = !handler.matchesID(originalIDs[id])
        let changed = pending != staged.contains(id) || !handler.matchesID(rows[index].handler?.id)
        if pending && !changed { return }
        if pending { staged.insert(id) } else { staged.remove(id) }
        rows[index].handler = handler
        if changed { onChange?() }
    }

    func applyAll() async -> Result<Void, Error> {
        guard !isLoading, !isApplying else { return .failure(SystemDefaultError.loadInProgress) }
        isApplying = true
        onChange?()
        defer {
            isApplying = false
            onChange?()
        }
        do {
            for row in rows where isStaged(row) {
                guard let handler = row.handler else { continue }
                let actual = try await Task.detached(priority: .userInitiated) { [systemDefaults] in
                    try await systemDefaults.apply(handler, to: row)
                }.value
                staged.remove(row.id)
                if row.isScheme {
                    originalIDs[row.id] = handler.id
                    continue
                }
                for index in rows.indices where rows[index].utiIdentifier == row.utiIdentifier {
                    let id = rows[index].id
                    originalIDs[id] = actual.id
                    if !staged.contains(id) { rows[index].handler = actual }
                }
            }
            return .success(())
        } catch { return .failure(error) }
    }

    func discardStagedChanges() {
        guard !isApplying else { return }
        for index in rows.indices where isStaged(rows[index]) {
            do {
                let handler = try systemDefaults.read(rows[index])
                rows[index].handler = handler
                originalIDs[rows[index].id] = handler?.id
            } catch { rows[index].handler = nil }
        }
        staged.removeAll()
        onChange?()
    }
}
