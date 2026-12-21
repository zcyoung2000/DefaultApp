import SwiftUI

extension IconGlyph {
    var symbolWeight: Font.Weight {
        switch self {
        case .audio, .code, .link: .bold
        case .grid, .document, .image, .video, .archive: .semibold
        }
    }

    var opticalScale: CGFloat {
        switch self {
        case .grid: 0.94
        case .document: 0.96
        case .image: 0.94
        case .audio: 0.98
        case .video: 0.90
        case .code: 0.78
        case .archive: 0.94
        case .link: 0.90
        }
    }

    var badgeGradientTop: Color {
        switch self {
        case .grid: Color(red: 0.49, green: 0.52, blue: 0.57)
        case .document: Color(red: 0.28, green: 0.63, blue: 1.00)
        case .image: Color(red: 0.76, green: 0.42, blue: 0.95)
        case .audio: Color(red: 1.00, green: 0.35, blue: 0.52)
        case .video: Color(red: 1.00, green: 0.42, blue: 0.36)
        case .code: Color(red: 0.19, green: 0.72, blue: 0.79)
        case .archive: Color(red: 1.00, green: 0.64, blue: 0.24)
        case .link: Color(red: 0.45, green: 0.44, blue: 0.98)
        }
    }

    var badgeGradientBottom: Color {
        switch self {
        case .grid: Color(red: 0.35, green: 0.38, blue: 0.43)
        case .document: Color(red: 0.04, green: 0.48, blue: 1.00)
        case .image: Color(red: 0.58, green: 0.25, blue: 0.84)
        case .audio: Color(red: 0.87, green: 0.17, blue: 0.36)
        case .video: Color(red: 0.88, green: 0.22, blue: 0.24)
        case .code: Color(red: 0.08, green: 0.52, blue: 0.60)
        case .archive: Color(red: 0.88, green: 0.45, blue: 0.07)
        case .link: Color(red: 0.30, green: 0.29, blue: 0.85)
        }
    }

    var softTint: Color {
        switch self {
        case .grid: Color(red: 0.40, green: 0.43, blue: 0.48)
        case .document: Color(red: 0.05, green: 0.47, blue: 0.96)
        case .image: Color(red: 0.60, green: 0.26, blue: 0.84)
        case .audio: Color(red: 0.89, green: 0.19, blue: 0.38)
        case .video: Color(red: 0.89, green: 0.24, blue: 0.24)
        case .code: Color(red: 0.08, green: 0.54, blue: 0.62)
        case .archive: Color(red: 0.87, green: 0.46, blue: 0.07)
        case .link: Color(red: 0.32, green: 0.31, blue: 0.86)
        }
    }
}

/// 侧边栏系统设置风彩色圆角徽标图标。
struct SidebarIconBadge: View {
    let glyph: IconGlyph
    var isSelectedInKeyWindow = false

    private let size: CGFloat = 20
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 5.5, style: .continuous) }

    var body: some View {
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [glyph.badgeGradientTop, glyph.badgeGradientBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            shape.strokeBorder(
                isSelectedInKeyWindow ? Color.white.opacity(0.48) : Color.black.opacity(0.08),
                lineWidth: isSelectedInKeyWindow ? 0.75 : 0.5
            )
            Image(systemName: glyph.rawValue)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 10.5 * glyph.opticalScale, weight: glyph.symbolWeight))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.14), radius: 0.5, y: 0.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 列表行与弹窗标题使用的柔和浅底圆角徽标。
struct FileTypeBadgeView: View {
    let glyph: IconGlyph
    var size: CGFloat = 30
    @Environment(\.colorScheme) private var colorScheme

    init(glyph: IconGlyph, size: CGFloat = 30) {
        self.glyph = glyph
        self.size = size
    }

    init(type: FileType, size: CGFloat = 30) {
        self.glyph = type.iconGlyph
        self.size = size
    }

    private var cornerRadius: CGFloat { round(size * 0.27) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    var body: some View {
        let isDark = colorScheme == .dark
        let foreground = isDark ? glyph.badgeGradientTop : glyph.softTint
        ZStack {
            shape.fill(glyph.softTint.opacity(isDark ? 0.22 : 0.11))
            shape.strokeBorder(glyph.softTint.opacity(isDark ? 0.30 : 0.16), lineWidth: 0.5)
            Image(systemName: glyph.rawValue)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: size * 0.45 * glyph.opticalScale, weight: glyph.symbolWeight))
                .foregroundStyle(foreground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
