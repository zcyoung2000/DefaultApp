import Foundation
import UniformTypeIdentifiers

enum AppCatalog {
    static let schemes = ["http", "https", "mailto", "ssh", "ftp", "sftp", "magnet"]
    private static let groups: [(FileType.Category, String)] = [
        (.document, "txt md rtf pdf doc docx xls xlsx ppt pptx csv pages numbers key epub"),
        (.image, "png jpg jpeg gif webp heic tiff bmp svg ico psd ai"),
        (.media, "mp3 wav flac aac m4a mp4 mov mkv avi webm"),
        (.code, "html css js ts json yaml yml xml java py go rs swift c cpp h sh sql toml"),
        (.archive, "zip tar gz tgz bz2 xz rar 7z")
    ]
    static func fileTypes() -> [FileType] {
        groups.flatMap { category, names in
            names.components(separatedBy: " ").map { name in
                let type = UTType(filenameExtension: name)
                return FileType(name: name, utiIdentifier: type?.identifier ?? "dyn.\(name)",
                                typeName: type?.localizedDescription ?? name.uppercased(), category: category)
            }
        }
    }
}
