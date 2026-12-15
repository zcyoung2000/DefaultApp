import AppKit
import CoreServices
import Synchronization

enum AppRegistry {
    private static let paths = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
        "\(NSHomeDirectory())/Applications", "/Developer/Applications", "/Applications/Xcode.app/Contents/Applications"]
    private static let excluded: Set<String> = ["com.apple.finder", "com.apple.loginwindow"]
    private static func registered(for type: FileType) -> [String] {
        if type.isScheme {
            return NSWorkspace.shared.urlsForApplications(toOpen: URL(string: type.name + ":")!)
                .compactMap { Bundle(url: $0)?.bundleIdentifier }
        }
        let roles: [LSRolesMask] = [.viewer, .editor]
        return Array(Set(roles.flatMap { role in
            LSCopyAllRoleHandlersForContentType(type.utiIdentifier as CFString, role)?.takeRetainedValue() as? [String] ?? []
        }))
    }
    typealias Candidates = (apps: [AppCandidate], recommendedIDs: Set<String>)
    private struct Catalog {
        let created = ContinuousClock.now
        let stamps: [Int]
        let installed: [AppCandidate]
        let ids: Set<String>
        var lists: [String: (handler: AppCandidate?, result: Candidates)] = [:]
    }
    private static let cache = Mutex<Catalog?>(nil)
    static func invalidate() { cache.withLock { $0 = nil } }
    static func candidates(for type: FileType) -> Candidates {
        cache.withLock { catalog in
            let stamps = paths.map { path in
                var info = stat()
                guard stat(path, &info) == 0 else { return 0 }
                return info.st_mtimespec.tv_sec &* 1_000_000_000 &+ info.st_mtimespec.tv_nsec
            }
            if catalog?.stamps != stamps || catalog.map({ $0.created.duration(to: .now) >= .seconds(30) }) == true {
                let apps = installedApps()
                catalog = Catalog(stamps: stamps, installed: apps, ids: Set(apps.map { $0.id.lowercased() }))
            }
            guard let current = catalog else { preconditionFailure("Missing application catalog") }
            let key = type.isScheme ? type.id : type.utiIdentifier
            if let list = current.lists[key], list.handler == type.handler { return list.result }
            let result = assemble(type, catalog: current)
            catalog?.lists[key] = (type.handler, result)
            return result
        }
    }
    private static func installedApps() -> [AppCandidate] {
        var apps: [AppCandidate] = [], seen = Set<String>()
        let manager = FileManager.default
        for directory in paths {
            let names = (try? manager.contentsOfDirectory(atPath: directory)) ?? []
            for name in names where name.hasSuffix(".app") {
                let url = URL(fileURLWithPath: directory + "/" + name)
                guard let id = Bundle(url: url)?.bundleIdentifier, !excluded.contains(id), seen.insert(id).inserted else { continue }
                apps.append(.app(at: url, id: id))
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    private static func assemble(_ type: FileType, catalog: Catalog) -> Candidates {
        let identifiers = registered(for: type)
        var apps = catalog.installed, seen = catalog.ids
        for id in identifiers where !excluded.contains(id.lowercased()) && !seen.contains(id.lowercased()) {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
                  let bundleID = Bundle(url: url)?.bundleIdentifier, seen.insert(bundleID.lowercased()).inserted else { continue }
            apps.append(.app(at: url, id: bundleID))
        }
        if let current = type.handler, !seen.contains(current.id.lowercased()) { apps.append(current) }
        if apps.count != catalog.installed.count {
            apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return (apps, Set(identifiers.map { $0.lowercased() }))
    }
}
