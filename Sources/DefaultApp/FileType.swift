import Foundation

struct AppCandidate: Identifiable, Hashable {
    let id, name, path: String
    func matchesID(_ other: String?) -> Bool { other?.caseInsensitiveCompare(id) == .orderedSame }
    static func appName(_ name: String) -> String { name.hasSuffix(".app") ? String(name.dropLast(4)) : name }
    static func app(at url: URL, id: String) -> Self {
        let name = (try? url.resourceValues(forKeys: [.localizedNameKey]))?.localizedName ?? url.lastPathComponent
        return Self(id: id, name: appName(name), path: url.path)
    }
}

enum IconGlyph: String, CaseIterable, Identifiable {
    case grid = "square.grid.2x2"
    case document = "doc.text"
    case image = "photo"
    case audio = "waveform"
    case video = "play.rectangle"
    case code = "chevron.left.forwardslash.chevron.right"
    case archive = "archivebox"
    case link = "link"

    var id: String { rawValue }
}

struct FileType: Identifiable, Hashable {
    enum Category: String, CaseIterable, Identifiable {
        case all = "全部类型", document = "文档", image = "图片", media = "音视频", code = "开发文件", archive = "压缩包"
        var id: String { rawValue }
        var iconGlyph: IconGlyph {
            switch self {
            case .all: .grid
            case .document: .document
            case .image: .image
            case .media: .audio
            case .code: .code
            case .archive: .archive
            }
        }
    }
    let name, utiIdentifier, typeName: String
    let category: Category
    var handler: AppCandidate?
    var isLoaded = false, hasLoadError = false
    var isScheme: Bool { category == .all }
    var id: String { isScheme ? "scheme:" + name : name }
    var fileExtension: String { name }
    var label: String { name }
    var displayName: String { isScheme ? "链接协议" : typeName.prefix(1).uppercased() + typeName.dropFirst() }
    var pickerTitle: String { "为 \(label) \(isScheme ? "链接" : "文件")选择默认应用" }
    var iconGlyph: IconGlyph {
        if isScheme { return .link }
        if category == .media && ["mp4", "mov", "mkv", "avi", "webm"].contains(name) { return .video }
        return category.iconGlyph
    }
}
