import AppKit
import CoreServices

/// 枚举本机已安装的 .app，用于候选应用列表。
enum AppRegistry {
    private static let searchPaths = [
        "/Applications",
        "/System/Applications",
        "/System/Applications/Utilities",
        "\(NSHomeDirectory())/Applications",
        "/Developer/Applications",
        "/Applications/Xcode.app/Contents/Applications",
    ]

    private static let excludedBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.loginwindow",
    ]

    /// 使用 Launch Services 的类型/协议注册信息筛选，与系统“打开方式”保持一致。
    static func candidates(for type: FileType, isScheme: Bool) -> (apps: [AppCandidate], recommendedIDs: Set<String>) {
        let identifiers: [String]
        if isScheme {
            identifiers = NSWorkspace.shared.urlsForApplications(
                toOpen: URL(string: "\(type.fileExtension):")!
            ).compactMap { Bundle(url: $0)?.bundleIdentifier }
        } else {
            let viewerIDs = LSCopyAllRoleHandlersForContentType(type.utiIdentifier as CFString, .viewer)?
                .takeRetainedValue() as? [String] ?? []
            let editorIDs = LSCopyAllRoleHandlersForContentType(type.utiIdentifier as CFString, .editor)?
                .takeRetainedValue() as? [String] ?? []
            identifiers = Array(Set(viewerIDs + editorIDs))
        }

        var apps = installedApps()
        var seen = Set(apps.map { $0.id.lowercased() })
        // 系统注册的应用可能装在扫描目录之外，也要出现在候选中。
        for identifier in identifiers where !excludedBundleIDs.contains(identifier.lowercased()) {
            guard !seen.contains(identifier.lowercased()),
                  let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier),
                  let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
            guard seen.insert(bundleID.lowercased()).inserted else { continue }
            apps.append(AppCandidate(
                id: bundleID,
                name: url.deletingPathExtension().lastPathComponent,
                path: url.path
            ))
        }
        // 保留当前（含暂存）应用，方便识别当前设置。
        if let current = type.handler, seen.insert(current.id.lowercased()).inserted {
            apps.append(current)
        }
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (apps, Set(identifiers.map { $0.lowercased() }))
    }

    /// 扫描并缓存。按名字排序。
    static func installedApps() -> [AppCandidate] {
        var results: [AppCandidate] = []
        var seen = Set<String>()

        for directory in searchPaths {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
                continue
            }
            for name in names where name.hasSuffix(".app") {
                let path = (directory as NSString).appendingPathComponent(name)
                guard let bundle = Bundle(url: URL(fileURLWithPath: path)),
                      let identifier = bundle.bundleIdentifier
                else { continue }
                guard !excludedBundleIDs.contains(identifier), !seen.contains(identifier) else { continue }
                seen.insert(identifier)
                results.append(
                    AppCandidate(
                        id: identifier,
                        name: (name as NSString).deletingPathExtension,
                        path: path
                    )
                )
            }
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
