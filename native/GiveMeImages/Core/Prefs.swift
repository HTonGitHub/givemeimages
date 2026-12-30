import Foundation
import SwiftUI

/// 用户偏好：夜间模式、主题色、背景、采集过滤选项。
final class Prefs: ObservableObject {
    static let shared = Prefs()

    static let maxRecentThemeColors = 11

    private enum Key {
        static let night = "night_mode"
        static let themeIndex = "theme_color"
        static let customColor = "custom_theme_color"
        static let recentColors = "recent_theme_colors"
        static let bgEnabled = "background_enabled"
        static let bgMask = "background_mask"
        static let filterGif = "filter_gif"
        static let filterSmall = "filter_small"
        static let minSize = "min_size"
        static let autoCrawl = "auto_crawl"
    }

    private let defaults = UserDefaults.standard

    @Published var nightMode: Bool {
        didSet { defaults.set(nightMode, forKey: Key.night) }
    }

    @Published var themeColorIndex: Int {
        didSet { defaults.set(themeColorIndex, forKey: Key.themeIndex) }
    }

    /// 非空表示使用自定义取色，否则使用预设索引。
    @Published var customThemeColor: UInt32? {
        didSet {
            if let value = customThemeColor {
                defaults.set(Int(value), forKey: Key.customColor)
            } else {
                defaults.removeObject(forKey: Key.customColor)
            }
        }
    }

    @Published private(set) var recentThemeColors: [UInt32]

    @Published var backgroundEnabled: Bool {
        didSet { defaults.set(backgroundEnabled, forKey: Key.bgEnabled) }
    }

    /// 背景遮罩强度 10...90，数值越大背景越淡。
    @Published var backgroundMask: Int {
        didSet { defaults.set(backgroundMask, forKey: Key.bgMask) }
    }

    @Published var filterGif: Bool {
        didSet { defaults.set(filterGif, forKey: Key.filterGif) }
    }

    @Published var filterSmall: Bool {
        didSet { defaults.set(filterSmall, forKey: Key.filterSmall) }
    }

    @Published var minImageSize: Int {
        didSet { defaults.set(minImageSize, forKey: Key.minSize) }
    }

    @Published var autoCrawlFromClipboard: Bool {
        didSet { defaults.set(autoCrawlFromClipboard, forKey: Key.autoCrawl) }
    }

    private init() {
        let d = UserDefaults.standard
        nightMode = d.object(forKey: Key.night) as? Bool ?? true
        themeColorIndex = d.object(forKey: Key.themeIndex) as? Int ?? 1
        if d.object(forKey: Key.customColor) != nil {
            customThemeColor = UInt32(truncatingIfNeeded: d.integer(forKey: Key.customColor))
        } else {
            customThemeColor = nil
        }
        recentThemeColors = (d.array(forKey: Key.recentColors) as? [String] ?? [])
            .compactMap { UInt32($0, radix: 16) }
            .prefix(Prefs.maxRecentThemeColors)
            .map { $0 }
        backgroundEnabled = d.object(forKey: Key.bgEnabled) as? Bool ?? false
        backgroundMask = d.object(forKey: Key.bgMask) as? Int ?? 50
        filterGif = d.object(forKey: Key.filterGif) as? Bool ?? true
        filterSmall = d.object(forKey: Key.filterSmall) as? Bool ?? true
        minImageSize = d.object(forKey: Key.minSize) as? Int ?? 200
        autoCrawlFromClipboard = d.object(forKey: Key.autoCrawl) as? Bool ?? true
    }

    /// 最近使用的颜色置前、去重、上限 11 个。
    func addRecentThemeColor(_ color: UInt32) {
        var colors = recentThemeColors.filter { $0 != color }
        colors.insert(color, at: 0)
        let trimmed = Array(colors.prefix(Prefs.maxRecentThemeColors))
        recentThemeColors = trimmed
        defaults.set(trimmed.map { String($0, radix: 16) }, forKey: Key.recentColors)
    }

    var accentColor: UInt32 {
        customThemeColor ?? ThemeCatalog.accents[min(max(themeColorIndex, 0), ThemeCatalog.accents.count - 1)].hex
    }

    var theme: AppTheme {
        AppTheme(accent: Color(rgb: accentColor), isDark: nightMode)
    }
}
