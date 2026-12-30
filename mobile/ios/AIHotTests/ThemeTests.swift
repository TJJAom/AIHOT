import SwiftUI
import XCTest
@testable import AIHot

/// 主題清單、深淺色、舊設定的升級與自訂主題。
final class ThemeTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "theme-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func palettes(_ theme: AppTheme) -> [AppTheme.Palette] { [theme.light, theme.dark].compactMap { $0 } }

    func testEveryThemeIsUniqueAndHasAPalette() {
        XCTAssertEqual(Set(AppTheme.all.map(\.id)).count, AppTheme.all.count)
        XCTAssertEqual(Set(AppTheme.all.map(\.name)).count, AppTheme.all.count)
        XCTAssertFalse(AppTheme.all.contains { $0.id == AppTheme.customID })
        for theme in AppTheme.all {
            XCTAssertFalse(palettes(theme).isEmpty, "\(theme.id) 沒有色票")
            // 淺色色票標成淺色、深色標成深色，卡片陰影與分類色才會選對。
            XCTAssertNotEqual(theme.light?.isDark, true, theme.id)
            XCTAssertNotEqual(theme.dark?.isDark, false, theme.id)
        }
        // 主題頁的分組剛好涵蓋全部，每一組都有東西。
        let grouped = AppTheme.Group.allCases.map { AppTheme.themes(in: $0).count }
        XCTAssertEqual(grouped.reduce(0, +), AppTheme.all.count)
        XCTAssertFalse(grouped.contains(0))
        // 已存的主題找不到（例如日後移除）時退回預設。
        XCTAssertEqual(AppTheme.find("不存在的主題").id, AppTheme.default.id)
    }

    func testSmallTextIsReadableInEveryTheme() {
        for theme in AppTheme.all {
            for palette in palettes(theme) {
                for (name, back) in [("頁面", palette.background), ("卡片", palette.surface)] {
                    let scheme = "\(theme.name)\(palette.isDark ? "深色" : "淺色")的\(name)"
                    XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.text4.rgbHex, back.rgbHex), 4.5, "\(scheme)：次要文字")
                    XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.accent.rgbHex, back.rgbHex), 4.5, "\(scheme)：強調色")
                }
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.accentContrast.rgbHex, palette.accent.rgbHex), 4.5, "\(theme.name)：強調色上的字")
            }
        }
    }

    func testAppearanceModeOnlyAffectsThemesWithBothSchemes() throws {
        let both = AppTheme.default
        XCTAssertTrue(both.supportsBoth)
        XCTAssertNil(both.preferredColorScheme(mode: .system))
        XCTAssertEqual(both.preferredColorScheme(mode: .dark), .dark)
        XCTAssertFalse(both.palette(for: .dark, mode: .light).isDark)
        XCTAssertTrue(both.palette(for: .dark, mode: .system).isDark)

        let darkOnly = try XCTUnwrap(AppTheme.all.first { $0.light == nil })
        XCTAssertFalse(darkOnly.supportsBoth)
        XCTAssertEqual(darkOnly.preferredColorScheme(mode: .light), .dark)
        XCTAssertTrue(darkOnly.palette(for: .light, mode: .light).isDark)
    }

    // MARK: 儲存與升級

    func testOldLightAndDarkChoicesBecomeTheSameThemeWithAMode() {
        defaults.set("dayacre-dark", forKey: "theme.id")
        var store = ThemeStore(defaults: defaults)
        XCTAssertEqual(store.themeID, "dayacre")
        XCTAssertEqual(store.appearance, .dark)

        defaults.set("dayacre-light", forKey: "theme.id")
        store = ThemeStore(defaults: defaults)
        XCTAssertEqual(store.themeID, "dayacre")
        XCTAssertEqual(store.appearance, .light)
    }

    /// 1.1.0 有的主題，升級後都還在。
    func testThemesFromTheLastVersionStillExist() {
        let old = ["dayacre", "carbon", "paper", "ink", "ocean", "forest", "sunset", "sakura", "lavender", "sepia", "nord",
                   "mint", "amber", "highcontrast", "terracotta", "paddy", "dusk", "mist", "indigo", "newsprint", "matcha",
                   "ricegold", "mono", "midnight", "aurora", "neon", "graphite", "rose"]
        for id in old { XCTAssertEqual(AppTheme.find(id).id, id, "少了主題 \(id)") }
    }

    func testChoicesArePersisted() {
        let store = ThemeStore(defaults: defaults)
        XCTAssertEqual(store.appearance, .system)
        XCTAssertEqual(store.fontScale, 1.0)
        store.themeID = "sepia"
        store.appearance = .dark
        store.fontScale = 1.2
        store.customGlow = true
        let reloaded = ThemeStore(defaults: defaults)
        XCTAssertEqual(reloaded.themeID, "sepia")
        XCTAssertEqual(reloaded.appearance, .dark)
        XCTAssertEqual(reloaded.fontScale, 1.2, accuracy: 0.0001)
        XCTAssertTrue(reloaded.customGlow)
    }

    func testTextIsSelectableUntilTurnedOff() {
        let store = ThemeStore(defaults: defaults)
        XCTAssertTrue(store.selectableText)
        store.selectableText = false
        XCTAssertFalse(ThemeStore(defaults: defaults).selectableText)
    }

    // MARK: 自訂主題與分類色

    func testCustomThemeFollowsBaseAndKeepsAccentReadable() throws {
        // 亮黃放在白底：強調色要被壓深到看得清楚。
        let light = AppTheme.custom(accent: 0xFFE000, base: .white, tinted: false)
        let lightPalette = try XCTUnwrap(light.light)
        XCTAssertEqual(light.id, AppTheme.customID)
        XCTAssertNil(light.dark)
        XCTAssertNotEqual(lightPalette.accent.rgbHex, 0xFFE000)
        XCTAssertGreaterThanOrEqual(ColorMath.contrast(lightPalette.accent.rgbHex, 0xFFFFFF), 3.5)

        // 純黑底：最底層維持全黑；極光綠本來就清楚，不動。
        let black = AppTheme.custom(accent: 0x3DE0B0, base: .black, tinted: true, glow: true)
        let blackPalette = try XCTUnwrap(black.dark)
        XCTAssertNil(black.light)
        XCTAssertEqual(blackPalette.background.rgbHex, 0x000000)
        XCTAssertEqual(blackPalette.accent.rgbHex, 0x3DE0B0)
        XCTAssertEqual(black.card, .glow)

        // 染色開關只影響底色，不影響文字顏色。
        let tinted = try XCTUnwrap(AppTheme.custom(accent: 0xB3121D, base: .paper, tinted: true).light)
        let plain = try XCTUnwrap(AppTheme.custom(accent: 0xB3121D, base: .paper, tinted: false).light)
        XCTAssertNotEqual(tinted.background.rgbHex, plain.background.rgbHex)
        XCTAssertEqual(tinted.text.rgbHex, plain.text.rgbHex)
    }

    func testCategoryTintIsMonochromeWhereTheThemeSaysSo() {
        let palette = AppTheme.webLight
        let first = Category.allCases[0], second = Category.allCases[1]
        XCTAssertEqual(first.tint(palette, monochrome: true), palette.accent)
        XCTAssertNotEqual(first.tint(palette, monochrome: false), second.tint(palette, monochrome: false))
        XCTAssertEqual(Category.tint(for: "沒有這個分類", palette, monochrome: false), palette.text4)
    }
}
