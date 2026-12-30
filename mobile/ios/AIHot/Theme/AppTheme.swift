import SwiftUI
import UIKit

// 主題的結構、深淺色、自訂主題與卡片外框。內建的主題清單在 ThemeCatalog.swift。

/// 深淺色模式。只對有兩套色票的主題有作用；只有一套的主題（例如霓虹）固定用那一套。
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "跟隨系統"
        case .light: "淺色"
        case .dark: "深色"
        }
    }
}

/// 主題定義。色票欄位對應網頁版 app.css 的 CSS 變數（bg / surface / ink / ink-3 / ink-4 / line / accent …），
/// 讓 App 與網站用同一套語彙。預設主題即網頁版淺色與深色的原值。
/// 主題除了顏色，還帶卡片外觀、頁面背景與分類要不要另外上色。
struct AppTheme: Identifiable, Hashable {
    /// 卡片外觀：細框、浮起（陰影）、發光（強調色的框與光暈）。
    enum CardStyle: Hashable { case outlined, elevated, glow }

    /// 頁面背景：素色、細網格、頂端一抹強調色。
    enum Backdrop: Hashable { case plain, grid, glow }

    struct Palette: Hashable {
        var isDark: Bool
        var background: Color      // --bg
        var sunk: Color            // --bg-sunk（按下、次級底）
        var surface: Color         // --surface（卡片）
        var daybar: Color          // --daybar（日期列）
        var text: Color            // --ink
        var text2: Color           // --ink-2
        var text3: Color           // --ink-3（摘要）
        var text4: Color           // --ink-4（來源、次要）
        var line: Color            // --line
        var lineStrong: Color      // --line-strong
        var lineSoft: Color        // --line-soft
        var accent: Color          // --accent
        var accentSoft: Color      // --accent-soft
        var accentContrast: Color  // --accent-contrast
        var note: Color            // --note（推薦理由）
        var hot: Color             // --hot
        var hotSoft: Color
        var amber: Color           // --amber-ink（精選徽章字）
        var amberSoft: Color
        var good: Color            // 下降、減少

        // 舊欄位別名，讓既有視圖不必全部改名。
        var surfaceAlt: Color { sunk }
        var secondaryText: Color { text4 }
        var divider: Color { line }
        var link: Color { accent }
    }

    let id: String
    let name: String
    let blurb: String
    let group: Group
    /// 只有深色的主題沒有淺色色票，反過來也一樣。
    let light: Palette?
    let dark: Palette?
    var card: CardStyle = .outlined
    var backdrop: Backdrop = .plain
    /// 分類不另外上色，一律用強調色（單色主題）。
    var monochrome = false

    var supportsBoth: Bool { light != nil && dark != nil }

    func palette(for scheme: ColorScheme, mode: AppearanceMode) -> Palette {
        guard let light else { return dark ?? AppTheme.webDark }
        guard let dark else { return light }
        switch mode {
        case .light: return light
        case .dark: return dark
        case .system: return scheme == .dark ? dark : light
        }
    }

    func preferredColorScheme(mode: AppearanceMode) -> ColorScheme? {
        if light == nil { return .dark }
        if dark == nil { return .light }
        switch mode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var swatch: [Color] {
        let a = light ?? dark ?? AppTheme.webLight
        let b = dark ?? light ?? AppTheme.webDark
        return [a.background, a.accent, b.background]
    }

    var style: ThemeStyle { ThemeStyle(card: card, backdrop: backdrop, monochrome: monochrome) }
}

/// 主題裡顏色以外的部分，經環境傳給卡片與頁面背景。
struct ThemeStyle: Hashable {
    var card: AppTheme.CardStyle = .outlined
    var backdrop: AppTheme.Backdrop = .plain
    var monochrome = false
}

extension Color {
    /// 轉成 24-bit RGB（sRGB；超出色域的值夾回 0 到 1）。
    var rgbHex: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return ColorMath.hex(r: Double(r), g: Double(g), b: Double(b))
    }
}

extension AppTheme {
    /// 以少數主色推導整套色票：其餘主題只需給底色、卡片、文字、強調色。
    static func derive(bg: UInt32, surface: UInt32, sunk: UInt32, ink: UInt32, ink4: UInt32, accent: UInt32,
                       dark: Bool, accentContrast: UInt32 = 0xFFFFFF, line: UInt32? = nil,
                       hot: UInt32? = nil, amber: UInt32? = nil, good: UInt32? = nil) -> Palette {
        let lineBase = line ?? (dark ? 0xFFFFFF : ink)
        let lineA: Double = line != nil ? 1 : (dark ? 0.09 : 0.14)
        let hotBase = hot ?? (dark ? 0xD86A52 : 0xB3402A)
        let amberBase = amber ?? (dark ? 0xD3B26A : 0x7C5A24)
        let goodBase = good ?? (dark ? 0x7BD3A0 : 0x2E7D4F)
        return .init(
            isDark: dark,
            background: Color(hex: bg), sunk: Color(hex: sunk), surface: Color(hex: surface), daybar: Color(hex: sunk),
            text: Color(hex: ink), text2: Color(hex: ink).opacity(0.9), text3: Color(hex: ink).opacity(dark ? 0.72 : 0.7), text4: Color(hex: ink4),
            line: Color(hex: lineBase, opacity: lineA), lineStrong: Color(hex: lineBase, opacity: lineA * 1.5), lineSoft: Color(hex: lineBase, opacity: lineA * 0.7),
            accent: Color(hex: accent), accentSoft: Color(hex: accent, opacity: dark ? 0.14 : 0.09), accentContrast: Color(hex: accentContrast),
            note: Color(hex: accent).opacity(0.85),
            hot: Color(hex: hotBase), hotSoft: Color(hex: hotBase, opacity: dark ? 0.12 : 0.1),
            amber: Color(hex: amberBase), amberSoft: Color(hex: amberBase, opacity: 0.12),
            good: Color(hex: goodBase))
    }

    /// 網頁版淺色（app.css :root）。
    static let webLight = Palette(
        isDark: false,
        background: Color(hex: 0xFAF9F6), sunk: Color(hex: 0xF3F3EF), surface: Color(hex: 0xFFFFFF), daybar: Color(hex: 0xF0F2EE),
        text: Color(hex: 0x202A30), text2: Color(hex: 0x303C42), text3: Color(hex: 0x59656B), text4: Color(hex: 0x657176),
        line: Color(hex: 0xDFE4E1), lineStrong: Color(hex: 0xD1D9D5), lineSoft: Color(hex: 0xE9EDE9),
        accent: Color(hex: 0x176B75), accentSoft: Color(hex: 0x176B75, opacity: 0.08), accentContrast: .white,
        note: Color(hex: 0x526F72), hot: Color(hex: 0xB3402A), hotSoft: Color(hex: 0xB3402A, opacity: 0.08),
        amber: Color(hex: 0x7C5A24), amberSoft: Color(hex: 0xB8873A, opacity: 0.1),
        good: Color(hex: 0x2E7D4F))

    /// 網頁版深色（app.css .dark）。
    static let webDark = Palette(
        isDark: true,
        background: Color(hex: 0x13191C), sunk: Color(hex: 0x182024), surface: Color(hex: 0x1A2226), daybar: Color(hex: 0x182024),
        text: Color(hex: 0xE7ECEB), text2: Color(hex: 0xD2DADA), text3: Color(hex: 0xA5B0B3), text4: Color(hex: 0x89979D),
        line: Color.white.opacity(0.08), lineStrong: Color.white.opacity(0.12), lineSoft: Color.white.opacity(0.06),
        accent: Color(hex: 0x12CCD8), accentSoft: Color(hex: 0x12CCD8, opacity: 0.12), accentContrast: .black,
        note: Color(hex: 0x8FB8A8), hot: Color(hex: 0xD86A52), hotSoft: Color(hex: 0xD86A52, opacity: 0.12),
        amber: Color(hex: 0xD3B26A), amberSoft: Color(hex: 0xD3B26A, opacity: 0.12),
        good: Color(hex: 0x7BD3A0))

    static let `default` = all[0]
    static func find(_ id: String) -> AppTheme { all.first { $0.id == id } ?? .default }
    static func themes(in group: Group) -> [AppTheme] { all.filter { $0.group == group } }

    // MARK: 自訂主題

    static let customID = "custom"

    /// 自訂主題的底色。
    enum CustomBase: String, CaseIterable, Identifiable {
        case paper, white, dark, black
        var id: String { rawValue }
        var label: String {
            switch self {
            case .paper: "紙感"
            case .white: "亮白"
            case .dark: "深灰"
            case .black: "純黑"
            }
        }
        var isDark: Bool { self == .dark || self == .black }

        fileprivate var colors: (bg: UInt32, surface: UInt32, sunk: UInt32, ink: UInt32, ink4: UInt32) {
            switch self {
            case .paper: (bg: 0xF7F4EC, surface: 0xFFFDF8, sunk: 0xEEE9DC, ink: 0x26221A, ink4: 0x6B6454)
            case .white: (bg: 0xF6F7F8, surface: 0xFFFFFF, sunk: 0xECEEF0, ink: 0x1C2024, ink4: 0x626A72)
            case .dark: (bg: 0x15181B, surface: 0x1D2125, sunk: 0x272C31, ink: 0xECEFF1, ink4: 0x97A0A8)
            case .black: (bg: 0x000000, surface: 0x0E0E0F, sunk: 0x1A1A1C, ink: 0xF5F5F5, ink4: 0x9E9EA3)
            }
        }
    }

    /// 使用者自己調的主題：一個底色加一個強調色。強調色在底色上不夠清楚時會自動壓深或提亮；
    /// tinted 開啟時底色會染一點強調色（純黑的最底層維持全黑，OLED 才省電）；glow 開啟時卡片發光、頁面頂端一抹強調色。
    static func custom(accent: UInt32, base: CustomBase, tinted: Bool, glow: Bool = false) -> AppTheme {
        let c = base.colors
        let dark = base.isDark
        let k = tinted ? 1.0 : 0.0
        let bg = base == .black ? c.bg : ColorMath.mix(c.bg, accent, (dark ? 0.07 : 0.05) * k)
        let surface = ColorMath.mix(c.surface, accent, (dark ? 0.05 : 0.02) * k)
        let sunk = ColorMath.mix(c.sunk, accent, (dark ? 0.09 : 0.07) * k)
        let shown = ColorMath.readable(accent, on: surface)
        let palette = derive(bg: bg, surface: surface, sunk: sunk, ink: c.ink, ink4: c.ink4, accent: shown,
                             dark: dark, accentContrast: ColorMath.onColor(shown))
        return AppTheme(id: customID, name: "自訂主題", blurb: "自己挑底色和強調色。", group: .classic,
                        light: dark ? nil : palette, dark: dark ? palette : nil,
                        card: glow ? .glow : .outlined, backdrop: glow ? .glow : .plain)
    }
}

@Observable
final class ThemeStore {
    var themeID: String { didSet { defaults.set(themeID, forKey: Self.key) } }
    /// 深淺色模式；只有一套色票的主題不看這個。
    var appearance: AppearanceMode { didSet { defaults.set(appearance.rawValue, forKey: Self.modeKey) } }
    var fontScale: Double { didSet { defaults.set(fontScale, forKey: Self.fontKey) } }
    /// 文章裡的字能不能長按選取（查詢、翻譯、拷貝）；預設可以。
    var selectableText: Bool { didSet { defaults.set(selectableText, forKey: Self.selectableKey) } }

    /// 自訂主題的設定：強調色（24-bit RGB）、底色、底色是否染一點強調色、卡片是否發光。
    var customAccent: UInt32 { didSet { defaults.set(Int(customAccent), forKey: Self.accentKey) } }
    var customBase: AppTheme.CustomBase { didSet { defaults.set(customBase.rawValue, forKey: Self.baseKey) } }
    var customTinted: Bool { didSet { defaults.set(customTinted, forKey: Self.tintKey) } }
    var customGlow: Bool { didSet { defaults.set(customGlow, forKey: Self.glowKey) } }

    private static let key = "theme.id"
    private static let modeKey = "theme.appearance"
    private static let fontKey = "theme.fontScale"
    private static let selectableKey = "text.selectable"
    private static let accentKey = "theme.custom.accent"
    private static let baseKey = "theme.custom.base"
    private static let tintKey = "theme.custom.tinted"
    private static let glowKey = "theme.custom.glow"
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.key) ?? AppTheme.default.id
        let savedMode = defaults.string(forKey: Self.modeKey).flatMap(AppearanceMode.init(rawValue:))
        // 以前「固定淺色」「固定深色」是兩個主題；現在是預設主題加上深淺色模式。
        switch saved {
        case "dayacre-light":
            themeID = "dayacre"; appearance = savedMode ?? .light
        case "dayacre-dark":
            themeID = "dayacre"; appearance = savedMode ?? .dark
        default:
            themeID = saved; appearance = savedMode ?? .system
        }
        let scale = defaults.double(forKey: Self.fontKey)
        fontScale = scale == 0 ? 1.0 : scale
        selectableText = defaults.object(forKey: Self.selectableKey) == nil ? true : defaults.bool(forKey: Self.selectableKey)
        // integer(forKey:) 連字串形式的數字也讀得到（啟動參數給的值是字串）；沒存過時用網站的青綠。
        let hasAccent = defaults.object(forKey: Self.accentKey) != nil
        customAccent = hasAccent ? UInt32(truncatingIfNeeded: defaults.integer(forKey: Self.accentKey)) & 0xFFFFFF : 0x176B75
        customBase = defaults.string(forKey: Self.baseKey).flatMap(AppTheme.CustomBase.init(rawValue:)) ?? .paper
        customTinted = defaults.object(forKey: Self.tintKey) == nil ? true : defaults.bool(forKey: Self.tintKey)
        customGlow = defaults.bool(forKey: Self.glowKey)
    }

    var customTheme: AppTheme { AppTheme.custom(accent: customAccent, base: customBase, tinted: customTinted, glow: customGlow) }
    var theme: AppTheme { themeID == AppTheme.customID ? customTheme : AppTheme.find(themeID) }
}

// MARK: 環境

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue: AppTheme.Palette = AppTheme.webLight
}

private struct ThemeStyleKey: EnvironmentKey {
    static let defaultValue = ThemeStyle()
}

extension EnvironmentValues {
    var palette: AppTheme.Palette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }

    var themeStyle: ThemeStyle {
        get { self[ThemeStyleKey.self] }
        set { self[ThemeStyleKey.self] = newValue }
    }
}

struct ThemedRoot<Content: View>: View {
    @Environment(ThemeStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let content: () -> Content

    var body: some View {
        let theme = store.theme
        let palette = theme.palette(for: scheme, mode: store.appearance)
        content()
            .environment(\.palette, palette)
            .environment(\.themeStyle, theme.style)
            .tint(palette.accent)
            .preferredColorScheme(theme.preferredColorScheme(mode: store.appearance))
            .background(palette.background.ignoresSafeArea())
    }
}

// MARK: 頁面背景與卡片外框

/// 頁面背景：主題的底色，加上主題自己的網格或光暈。
struct ThemeBackdrop: View {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style

    var body: some View {
        ZStack {
            palette.background
            switch style.backdrop {
            case .plain:
                EmptyView()
            case .grid:
                GridLines(spacing: 24)
                    .stroke(palette.accent.opacity(0.055), lineWidth: 0.5)
                RadialGradient(colors: [palette.accent.opacity(0.08), palette.accent.opacity(0)],
                               center: .top, startRadius: 0, endRadius: 460)
            case .glow:
                RadialGradient(colors: [palette.accent.opacity(palette.isDark ? 0.17 : 0.1), palette.accent.opacity(0)],
                               center: .top, startRadius: 0, endRadius: 520)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// 等距的細格線。
struct GridLines: Shape {
    let spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX
        while x <= rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            x += spacing
        }
        var y = rect.minY
        while y <= rect.maxY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += spacing
        }
        return path
    }
}

/// 卡片外框：照主題的卡片風格畫底、框與陰影。全 App 的卡片都走這裡。
/// 陰影畫在底色形狀上；直接對整張卡片加 `.shadow`，卡片裡每一行字也會各自出現影子，捲動時也比較吃力。
struct CardSurface: ViewModifier {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style
    var radius: CGFloat = 14
    /// 疊在卡片底色上的一層色（例如 AI 導讀用強調色的淡色）。
    var tint: Color? = nil

    func body(content: Content) -> some View {
        content
            .background { base }
            .overlay { border }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    private var base: some View {
        ZStack {
            switch style.card {
            case .outlined:
                shape.fill(palette.surface).shadow(color: .black.opacity(palette.isDark ? 0 : 0.03), radius: 1.5, y: 1)
            case .elevated:
                shape.fill(palette.surface).shadow(color: .black.opacity(palette.isDark ? 0.36 : 0.07), radius: 9, y: 4)
            case .glow:
                shape.fill(palette.surface).shadow(color: palette.accent.opacity(0.1), radius: 9, y: 3)
            }
            if let tint { shape.fill(tint) }
        }
    }

    @ViewBuilder private var border: some View {
        switch style.card {
        case .outlined:
            shape.strokeBorder(palette.line, lineWidth: 1)
        case .elevated:
            shape.strokeBorder(palette.lineSoft, lineWidth: 0.5)
        case .glow:
            shape.strokeBorder(LinearGradient(colors: [palette.accent.opacity(0.42), palette.accent.opacity(0.07)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }
}

extension View {
    /// 卡片的底、框與陰影，照主題的卡片風格。
    func cardSurface(radius: CGFloat = 14, tint: Color? = nil) -> some View {
        modifier(CardSurface(radius: radius, tint: tint))
    }
}

// MARK: 分類色

extension Category {
    /// 分類的代表色；單色主題一律回強調色。色碼在 Support/CategoryColors.swift（小工具也用）。
    func tint(_ palette: AppTheme.Palette, monochrome: Bool) -> Color {
        monochrome ? palette.accent : color(dark: palette.isDark)
    }

    static func tint(for key: String?, _ palette: AppTheme.Palette, monochrome: Bool) -> Color {
        guard let key, let category = Category(rawValue: key) else { return palette.text4 }
        return category.tint(palette, monochrome: monochrome)
    }
}
