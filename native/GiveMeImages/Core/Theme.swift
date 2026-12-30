import SwiftUI
import UIKit

/// 十二套预设主题色，与 Android 版 ThemeManager.accentColors 一致。
enum ThemeCatalog {
    struct Accent {
        let name: String
        let hex: UInt32
    }

    static let accents: [Accent] = [
        Accent(name: "蓝", hex: 0x1E88E5),
        Accent(name: "绿", hex: 0x07C160),
        Accent(name: "紫", hex: 0x7C4DFF),
        Accent(name: "橙", hex: 0xFF6D00),
        Accent(name: "红", hex: 0xE53935),
        Accent(name: "粉", hex: 0xD81B60),
        Accent(name: "青", hex: 0x00897B),
        Accent(name: "天青", hex: 0x00838F),
        Accent(name: "靛", hex: 0x3949AB),
        Accent(name: "柠檬", hex: 0x689F38),
        Accent(name: "琥珀", hex: 0xF9A825),
        Accent(name: "石板", hex: 0x546E7A)
    ]

    static func color(at index: Int) -> Color {
        Color(rgb: accents[min(max(index, 0), accents.count - 1)].hex)
    }
}

/// 日/夜间 + 主题色合成后的配色集合。
struct AppTheme {
    let accent: Color
    let isDark: Bool

    var background: Color { isDark ? Color(rgb: 0x303030) : Color(rgb: 0xF7F7F7) }
    var surface: Color { isDark ? Color(rgb: 0x3A3A3A) : Color(rgb: 0xFFFFFF) }
    var surfaceElevated: Color { isDark ? Color(rgb: 0x454545) : Color(rgb: 0xFFFFFF) }
    var textPrimary: Color { isDark ? .white : Color(rgb: 0x1C1B1F) }
    var textSecondary: Color { isDark ? Color.white.opacity(0.70) : Color(rgb: 0x49454F) }
    var divider: Color { isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08) }
    var accentSoft: Color { accent.opacity(isDark ? 0.28 : 0.16) }
    var fieldFill: Color { isDark ? Color(rgb: 0x3A3A3A) : Color(rgb: 0xFFFFFF) }
    var scrim: Color { isDark ? Color.black.opacity(0.55) : Color.black.opacity(0.35) }
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255.0,
            green: Double((rgb >> 8) & 0xFF) / 255.0,
            blue: Double(rgb & 0xFF) / 255.0,
            opacity: 1.0
        )
    }

    /// 转回 0xRRGGBB，用于保存自定义取色。
    var rgbHex: UInt32? {
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        let r = UInt32((min(max(red, 0), 1) * 255).rounded())
        let g = UInt32((min(max(green, 0), 1) * 255).rounded())
        let b = UInt32((min(max(blue, 0), 1) * 255).rounded())
        return (r << 16) | (g << 8) | b
    }
}

extension UInt32 {
    var hexString: String { String(format: "#%06X", self & 0xFFFFFF) }
}

/// 让配色随 Prefs 变化传播到所有子视图。
private struct ThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme(accent: Color(rgb: 0x7C4DFF), isDark: true)
}

extension EnvironmentValues {
    var theme: AppTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
