import AppKit
import CoreServices
import UniformTypeIdentifiers

enum DutiError: LocalizedError {
    case missingBinary, loadInProgress
    case failed(command: String, status: Int32, output: String)
    case verificationFailed(type: String, expected: String, actual: String?)
    var errorDescription: String? {
        switch self {
        case .missingBinary: return "未找到 duti，请重新检测并安装。"
        case .loadInProgress: return "默认应用仍在读取，请稍后再试。"
        case let .failed(command, status, output):
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty ? "duti 执行失败（\(command)，退出码 \(status)）" : detail
        case let .verificationFailed(type, expected, actual):
            let result = actual.map { "系统返回了 \($0)" } ?? "系统未返回默认应用"
            return "\(type) 的默认应用未确认生效。预期 \(expected)，\(result)"
        }
    }
}

struct DutiClient {
    let binaryURL: URL?
    var useSystemLookup = false
    var useSystemSchemes = false
    var isAvailable: Bool { binaryURL != nil }
    func readAll(_ rows: [FileType]) -> [Result<AppCandidate?, Error>] {
        var resolved: [String: AppCandidate] = [:]
        return rows.map { row in Result { try read(row, resolved: &resolved) } }
    }
    func read(_ row: FileType) throws -> AppCandidate? {
        var resolved: [String: AppCandidate] = [:]
        return try read(row, resolved: &resolved)
    }
    private func read(_ row: FileType, resolved: inout [String: AppCandidate]) throws -> AppCandidate? {
        if row.isScheme {
            if useSystemSchemes, isAvailable, let scheme = URL(string: row.name + ":"),
               let url = NSWorkspace.shared.urlForApplication(toOpen: scheme), let id = Bundle(url: url)?.bundleIdentifier {
                if let app = resolved[id], app.path == url.path { return app }
                let app = AppCandidate.app(at: url, id: id)
                resolved[id] = app
                return app
            }
            return try schemeHandler(row.name)
        }
        if useSystemLookup, isAvailable, !row.utiIdentifier.hasPrefix("dyn."),
           let identifier = LSCopyDefaultRoleHandlerForContentType(row.utiIdentifier as CFString, .all)?.takeRetainedValue() {
            let id = identifier as String
            if let app = resolved[id] { return app }
            if let app = candidate(id) {
                resolved[id] = app
                return app
            }
        }
        return try defaultHandler(forExtension: row.name)
    }

    private func schemeHandler(_ name: String) throws -> AppCandidate? {
        do {
            let id = try run(["-d", name]).trimmingCharacters(in: .whitespacesAndNewlines)
            return id.isEmpty ? nil : candidate(id) ?? AppCandidate(id: id, name: id, path: "")
        } catch let DutiError.failed(_, 1, message) where
            message.trimmingCharacters(in: .whitespacesAndNewlines) == "\(name): no default handler" { return nil }
    }

    func defaultHandler(forExtension ext: String) throws -> AppCandidate? {
        let lines = try run(["-x", ext]).split(separator: "\n").map(String.init)
        guard lines.count >= 3 else { return nil }
        let path = lines[1].trimmingCharacters(in: .whitespaces)
        guard !path.isEmpty else { return nil }
        let id = lines[2].trimmingCharacters(in: .whitespaces)
        return candidate(id) ?? AppCandidate(id: id, name: AppCandidate.appName(lines[0]), path: path)
    }
    private func candidate(_ id: String) -> AppCandidate? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { .app(at: $0, id: id) }
    }
    func setDefaultHandler(bundleID: String, forContentType uti: String) throws {
        _ = try run(["-s", bundleID, uti, "all"])
    }
    func apply(_ handler: AppCandidate, to row: FileType) throws -> AppCandidate {
        if row.isScheme { _ = try run(["-s", handler.id, row.name]) }
        else { try setDefaultHandler(bundleID: handler.id, forContentType: row.utiIdentifier) }
        let actual = try row.isScheme ? schemeHandler(row.name) : defaultHandler(forExtension: row.name)
        guard let actual, actual.id == handler.id else {
            throw DutiError.verificationFailed(type: row.isScheme ? row.name + "://" : row.label,
                                               expected: handler.id, actual: actual?.id)
        }
        return actual
    }

    private func run(_ arguments: [String]) throws -> String {
        guard let binaryURL else { throw DutiError.missingBinary }
        let process = Process(), stdout = Pipe(), stderr = Pipe()
        process.executableURL = binaryURL
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let errors = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let status = process.terminationStatus
        guard status == 0 || (arguments.first == "-x" && status == 2) else {
            throw DutiError.failed(command: ([binaryURL.path] + arguments).joined(separator: " "),
                                   status: status, output: String(data: errors, encoding: .utf8) ?? "")
        }
        return String(data: output, encoding: .utf8) ?? ""
    }
}
