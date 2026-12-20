import AppKit
import UniformTypeIdentifiers

enum SystemDefaultError: LocalizedError {
    case loadInProgress
    case systemFailure(type: String, message: String)
    case verificationFailed(type: String, expected: String, actual: String?)

    var errorDescription: String? {
        switch self {
        case .loadInProgress:
            return "默认应用仍在读取，请稍后再试。"
        case let .systemFailure(type, message):
            return "macOS 没有完成 \(type) 的默认应用确认：\(message)"
        case let .verificationFailed(type, expected, actual):
            let result = actual.map { "系统返回了 \($0)" } ?? "系统未返回默认应用"
            return "\(type) 的默认应用未确认生效。预期 \(expected)，\(result)"
        }
    }
}

struct SystemDefaultClient {
    func readAll(_ rows: [FileType]) -> [Result<AppCandidate?, Error>] {
        var resolved: [String: AppCandidate] = [:]
        return rows.map { row in Result { try read(row, resolved: &resolved) } }
    }

    func read(_ row: FileType) throws -> AppCandidate? {
        var resolved: [String: AppCandidate] = [:]
        return try read(row, resolved: &resolved)
    }

    private func read(_ row: FileType, resolved: inout [String: AppCandidate]) throws -> AppCandidate? {
        let workspace = NSWorkspace.shared
        let applicationURL: URL?
        if row.isScheme {
            guard let url = URL(string: row.name + ":") else { return nil }
            applicationURL = workspace.urlForApplication(toOpen: url)
        } else {
            applicationURL = workspace.urlForApplication(toOpen: UTType(importedAs: row.utiIdentifier))
        }
        guard let applicationURL else { return nil }
        if let app = resolved[applicationURL.path] { return app }
        guard let bundleID = Bundle(url: applicationURL)?.bundleIdentifier else { return nil }
        let app = AppCandidate.app(at: applicationURL, id: bundleID)
        resolved[applicationURL.path] = app
        return app
    }

    func apply(_ handler: AppCandidate, to row: FileType, experimentalAutoConfirm: Bool = false) async throws -> AppCandidate {
        guard !handler.path.isEmpty, FileManager.default.fileExists(atPath: handler.path) else {
            throw SystemDefaultError.systemFailure(type: row.label, message: "所选应用不存在或已移除。")
        }

        let applicationURL = URL(fileURLWithPath: handler.path)
        let confirmationWatcher: Task<Void, Never>?
        if experimentalAutoConfirm && !row.isScheme && ExperimentalConsentAssistant.isTrusted {
            confirmationWatcher = Task {
                await ExperimentalConsentAssistant.watch(
                    extension: row.fileExtension,
                    applicationName: handler.name,
                    bundleID: handler.id
                )
            }
        } else {
            confirmationWatcher = nil
        }

        let error: Error? = await withCheckedContinuation { continuation in
            Task { @MainActor in
                if row.isScheme {
                    NSWorkspace.shared.setDefaultApplication(
                        at: applicationURL,
                        toOpenURLsWithScheme: row.name,
                        completion: { error in continuation.resume(returning: error) }
                    )
                } else {
                    NSWorkspace.shared.setDefaultApplication(
                        at: applicationURL,
                        toOpen: UTType(importedAs: row.utiIdentifier),
                        completion: { error in continuation.resume(returning: error) }
                    )
                }
            }
        }
        confirmationWatcher?.cancel()
        if let error {
            throw SystemDefaultError.systemFailure(type: row.label, message: error.localizedDescription)
        }

        for delay in [80, 200, 400, 800] {
            if let actual = try? read(row), handler.matchesID(actual.id) { return actual }
            try await Task.sleep(for: .milliseconds(delay))
        }
        let actual = try read(row)
        guard let actual, handler.matchesID(actual.id) else {
            throw SystemDefaultError.verificationFailed(
                type: row.isScheme ? row.name + "://" : row.label,
                expected: handler.id,
                actual: actual?.id
            )
        }
        return actual
    }
}
