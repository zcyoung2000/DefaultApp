import Foundation

@MainActor final class AppModel {
    private(set) var rows = AppCatalog.fileTypes() + AppCatalog.schemes.map {
        FileType(name: $0, utiIdentifier: "", typeName: "URL Scheme", category: .all)
    }
    var fileTypes: [FileType] { Array(rows.dropLast(AppCatalog.schemes.count)) }
    var schemes: [FileType] { Array(rows.suffix(AppCatalog.schemes.count)) }
    private(set) var lastLoadError: Error?
    private(set) var isLoading = false
    var onChange: (() -> Void)?
    private var duti: DutiClient
    private var staged = Set<String>()
    private var originalIDs: [String: String] = [:]
    private var generation = 0
    var isDutiAvailable: Bool { duti.isAvailable }
    var pendingChangeCount: Int { staged.count }
    func isStaged(_ type: FileType) -> Bool { staged.contains(type.id) }
    func isSchemeStaged(_ name: String) -> Bool { staged.contains("scheme:" + name) }
    init(duti: DutiClient = DutiClient(binaryURL: nil)) { self.duti = duti }

    func useDuti(at binary: URL?, useSystemSchemes: Bool) {
        duti = DutiClient(binaryURL: binary, useSystemLookup: true, useSystemSchemes: useSystemSchemes)
        lastLoadError = nil
        reload()
    }

    func reload() {
        generation &+= 1
        isLoading = isDutiAvailable
        onChange?()
        guard isLoading else { return }
        Task { [generation, duti, rows] in
            let results = await Task.detached(priority: .userInitiated) {
                duti.readAll(rows)
            }.value
            guard generation == self.generation else { return }
            lastLoadError = nil
            for (index, result) in results.enumerated() {
                let id = rows[index].id
                do {
                    let handler = try result.get()
                    originalIDs[id] = handler?.id
                    if let handler, handler.id == self.rows[index].handler?.id { staged.remove(id) }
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
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let pending = originalIDs[id] != handler.id
        let changed = pending != staged.contains(id) || rows[index].handler?.id != handler.id
        if pending && !changed { return }
        if pending { staged.insert(id) } else { staged.remove(id) }
        rows[index].handler = handler
        if changed { onChange?() }
    }

    func applyAll() -> Result<Void, Error> {
        guard !isLoading else { return .failure(DutiError.loadInProgress) }
        defer { onChange?() }
        return Result {
            for row in rows where isStaged(row) {
                guard let handler = row.handler else { continue }
                let actual = try duti.apply(handler, to: row)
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
        }
    }

    func discardStagedChanges() {
        for index in rows.indices where isStaged(rows[index]) {
            do {
                let handler = try duti.read(rows[index])
                rows[index].handler = handler
                originalIDs[rows[index].id] = handler?.id
            } catch { rows[index].handler = nil }
        }
        staged.removeAll()
        onChange?()
    }
}
