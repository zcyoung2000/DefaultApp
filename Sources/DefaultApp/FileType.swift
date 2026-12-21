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
    case grid = "square.grid.2x2.fill"
    case document = "doc.text.fill"
    case image = "photo.fill"
    case audio = "waveform"
    case video = "play.rectangle.fill"
    case code = "chevron.left.forwardslash.chevron.right"
    case archive = "archivebox.fill"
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
    var displayName: String {
        if isScheme {
            return switch name.lowercased() {
            case "http": "网页链接协议"
            case "https": "加密网页链接协议"
            case "mailto": "电子邮件协议"
            case "ssh": "安全终端连接协议"
            case "ftp": "文件传输协议"
            case "sftp": "加密文件传输协议"
            case "magnet": "磁力链接协议"
            default: "链接协议"
            }
        }
        return typeName.prefix(1).uppercased() + typeName.dropFirst()
    }
    var pickerTitle: String { "为 \(label) \(isScheme ? "链接" : "文件")选择默认应用" }
    var iconGlyph: IconGlyph {
        if isScheme { return .link }
        if category == .media && ["mp4", "mov", "mkv", "avi", "webm"].contains(name) { return .video }
        return category.iconGlyph
    }
}
