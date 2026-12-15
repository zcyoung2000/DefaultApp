import Foundation

enum DutiStatus: Equatable {
    case checking
    case missing
    case installing
    case unavailable(String)
    case ready(URL, version: String?)

    var isBusy: Bool {
        self == .checking || self == .installing
    }

    var title: String {
        switch self {
        case .checking: "正在检测"
        case .missing: "未安装"
        case .installing: "正在安装"
        case .unavailable: "不可用"
        case .ready: "已安装"
        }
    }
}

struct DutiSetup: Sendable {
    var externalBinaries = ["/opt/homebrew/bin/duti", "/usr/local/bin/duti", "/opt/local/bin/duti"]
        .map(URL.init(fileURLWithPath:))
    var localBinary = URL.applicationSupportDirectory.appending(path: "DefaultApp/bin/duti")
    var bundledBinary = Bundle.main.bundleURL.appending(path: "Contents/Helpers/duti")
    var bundledVersion = Bundle.main.object(forInfoDictionaryKey: "DutiVersion") as? String

    func inspect() -> DutiStatus {
        var failedPath: String?
        for binary in externalBinaries + [localBinary] where FileManager.default.fileExists(atPath: binary.path) {
            guard let output = probe(binary) else {
                failedPath = failedPath ?? binary.path
                continue
            }
            return .ready(binary, version: version(for: binary, output: output))
        }
        if let failedPath {
            return .unavailable("无法运行 \(failedPath)。可以为当前用户安装一份可用的 duti。")
        }
        return .missing
    }

    func install() -> DutiStatus {
        let current = inspect()
        if case .ready = current { return current }
        let manager = FileManager.default
        guard manager.isExecutableFile(atPath: bundledBinary.path) else {
            return .unavailable("应用缺少离线安装组件。请重新下载完整应用，或运行 brew install duti 后重新检测。")
        }
        let directory = localBinary.deletingLastPathComponent()
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            try manager.copyItem(at: bundledBinary, to: temporary)
            defer { try? manager.removeItem(at: temporary) }
            guard probe(temporary) != nil else {
                return .unavailable("随应用提供的 duti 未通过运行检查。请检查系统兼容性后重试。")
            }
            if manager.fileExists(atPath: localBinary.path) {
                _ = try manager.replaceItemAt(localBinary, withItemAt: temporary, options: .usingNewMetadataOnly)
            } else {
                try manager.moveItem(at: temporary, to: localBinary)
            }
            return inspect()
        } catch {
            return .unavailable("安装失败。\(error.localizedDescription)")
        }
    }

    private func probe(_ binary: URL) -> String? {
        let process = Process()
        let output = Pipe()
        let finished = DispatchSemaphore(value: 0)
        process.executableURL = binary
        process.arguments = ["-V"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        guard finished.wait(timeout: .now() + 3) == .success else {
            if process.isRunning { process.terminate() }
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private func version(for binary: URL, output: String) -> String? {
        if output != "INTERNAL" { return output }
        let folder = binary.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent()
        if folder.deletingLastPathComponent().path.hasSuffix("/Cellar/duti") { return folder.lastPathComponent }
        if binary == localBinary, FileManager.default.contentsEqual(atPath: binary.path, andPath: bundledBinary.path) {
            return bundledVersion
        }
        return nil
    }
}
