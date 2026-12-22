import SwiftUI

// 日耕的主題清單：三組共 38 套。每一套的次要文字與強調色，在頁面底色和卡片上的對比都在 4.5:1 以上
// （ThemeTests 會檢查）。

extension AppTheme {
    enum Group: String, CaseIterable, Identifiable {
        case dayacre, night, classic

        var id: String { rawValue }
        var title: String {
            switch self {
            case .dayacre: "日耕系列"
            case .night: "夜光系列"
            case .classic: "經典"
            }
        }
        var blurb: String {
            switch self {
            case .dayacre: "田、天色與節氣的顏色。"
            case .night: "深色專用，有自己的背景，卡片會發光或浮起。"
            case .classic: "耐看的素色配色。"
            }
        }
    }

    static let all: [AppTheme] = dayacreSeries + nightSeries + classics

    // MARK: 日耕系列

    private static let dayacreSeries: [AppTheme] = [
        AppTheme(id: "dayacre", name: "日耕原色", blurb: "和網站同一套顏色。", group: .dayacre, light: webLight, dark: webDark),
        AppTheme(id: "emblem", name: "晨耕", blurb: "墨綠配金，米白紙底。", group: .dayacre,
                 light: derive(bg: 0xF6F1E4, surface: 0xFFFCF3, sunk: 0xEDE6D3, ink: 0x1E2A1F, ink4: 0x5F6757, accent: 0x1F5A33, dark: false, amber: 0x7D5F17),
                 dark: derive(bg: 0x0F1712, surface: 0x16211A, sunk: 0x1E2C23, ink: 0xECE9DC, ink4: 0x9AA595, accent: 0xD9B45A, dark: true, accentContrast: 0x14180F, amber: 0xD9B45A),
                 card: .elevated),
        AppTheme(id: "paddy", name: "水田青", blurb: "插秧後的水田，清新的青綠。", group: .dayacre,
                 light: derive(bg: 0xF0F8F4, surface: 0xFFFFFF, sunk: 0xDDEFE5, ink: 0x14291F, ink4: 0x587365, accent: 0x0B7A53, dark: false),
                 dark: derive(bg: 0x0C1814, surface: 0x13231D, sunk: 0x1B3028, ink: 0xE4F2EB, ink4: 0x8CAA9C, accent: 0x4FD1A1, dark: true, accentContrast: 0x0C1814)),
        AppTheme(id: "ricegold", name: "稻穗金", blurb: "收成時的稻田，米白配金黃。", group: .dayacre,
                 light: derive(bg: 0xFBF6E6, surface: 0xFFFDF4, sunk: 0xF2E8CB, ink: 0x2C2410, ink4: 0x756945, accent: 0x876200, dark: false),
                 dark: nil, card: .elevated),
        AppTheme(id: "matcha", name: "抹茶", blurb: "茶綠色系，溫潤耐讀。", group: .dayacre,
                 light: derive(bg: 0xF3F6EA, surface: 0xFCFDF6, sunk: 0xE5EBD3, ink: 0x262E1A, ink4: 0x646E50, accent: 0x537411, dark: false),
                 dark: nil),
        AppTheme(id: "terracotta", name: "紅磚", blurb: "暖白配磚紅，像老街的牆。", group: .dayacre,
                 light: derive(bg: 0xFBF4F0, surface: 0xFFFFFF, sunk: 0xF4E4DB, ink: 0x2E1D17, ink4: 0x7A6055, accent: 0xAC4227, dark: false),
                 dark: derive(bg: 0x1B1210, surface: 0x271A17, sunk: 0x352420, ink: 0xF6EAE5, ink4: 0xB59C92, accent: 0xF0825F, dark: true, accentContrast: 0x1B1210)),
        AppTheme(id: "dusk", name: "暮紫", blurb: "傍晚天邊的紫紅色。", group: .dayacre,
                 light: derive(bg: 0xFBF4F8, surface: 0xFFFFFF, sunk: 0xF3E3EC, ink: 0x2D1A2A, ink4: 0x7C6176, accent: 0xA8327E, dark: false),
                 dark: derive(bg: 0x1A0F1C, surface: 0x261729, sunk: 0x35213A, ink: 0xF6E9F3, ink4: 0xB79DB3, accent: 0xF078C0, dark: true, accentContrast: 0x1A0F1C)),
        AppTheme(id: "mist", name: "晨霧", blurb: "中性灰階配石板藍，安靜不搶眼。", group: .dayacre,
                 light: derive(bg: 0xF4F5F7, surface: 0xFFFFFF, sunk: 0xE8EAEE, ink: 0x1F2328, ink4: 0x656D76, accent: 0x4B5B6E, dark: false),
                 dark: derive(bg: 0x16181C, surface: 0x1E2126, sunk: 0x282C33, ink: 0xE6E9EE, ink4: 0x959DA8, accent: 0xA9B8CC, dark: true, accentContrast: 0x16181C)),
        AppTheme(id: "airgray", name: "陰天", blurb: "低彩度的灰藍。", group: .dayacre,
                 light: derive(bg: 0xF1F3F5, surface: 0xFAFBFC, sunk: 0xE3E7EA, ink: 0x1F272E, ink4: 0x5A6670, accent: 0x3B6689, dark: false),
                 dark: derive(bg: 0x15191D, surface: 0x1D2329, sunk: 0x272E35, ink: 0xE4E9ED, ink4: 0x96A3AE, accent: 0x8FBADB, dark: true, accentContrast: 0x10151A)),
        AppTheme(id: "camo", name: "橄欖", blurb: "橄欖綠與卡其。", group: .dayacre,
                 light: derive(bg: 0xF1F0E4, surface: 0xFBFAF1, sunk: 0xE3E2D0, ink: 0x262B1C, ink4: 0x5D6249, accent: 0x55652B, dark: false),
                 dark: derive(bg: 0x14170F, surface: 0x1D2116, sunk: 0x282D1E, ink: 0xE9EAD9, ink4: 0xA0A588, accent: 0xB4C36A, dark: true, accentContrast: 0x14170F)),
        AppTheme(id: "indigo", name: "靛藍", blurb: "藍染的靛色，沉著耐看。", group: .dayacre,
                 light: derive(bg: 0xF4F5FB, surface: 0xFFFFFF, sunk: 0xE5E8F6, ink: 0x171B3A, ink4: 0x5E6489, accent: 0x3F4BC4, dark: false),
                 dark: derive(bg: 0x0E1024, surface: 0x171A36, sunk: 0x21254A, ink: 0xE8EAFA, ink4: 0x969CC6, accent: 0x8E9BFF, dark: true, accentContrast: 0x0E1024)),
        AppTheme(id: "porcelain", name: "青花", blurb: "白瓷底配鈷藍。", group: .dayacre,
                 light: derive(bg: 0xF7F9FC, surface: 0xFFFFFF, sunk: 0xE8EEF6, ink: 0x14203A, ink4: 0x5A6B8A, accent: 0x1F4FA3, dark: false),
                 dark: derive(bg: 0x0A1024, surface: 0x121A33, sunk: 0x1B2545, ink: 0xE9EEFA, ink4: 0x97A5C6, accent: 0x8FB1F5, dark: true, accentContrast: 0x0A1024),
                 card: .elevated),
        AppTheme(id: "cinnabar", name: "硃砂", blurb: "紙色配硃批的紅。", group: .dayacre,
                 light: derive(bg: 0xFAF6EF, surface: 0xFFFDF8, sunk: 0xF0E9DC, ink: 0x2A211C, ink4: 0x76675C, accent: 0xB5321F, dark: false, hot: 0x9A2A12),
                 dark: derive(bg: 0x171210, surface: 0x211A17, sunk: 0x2D2420, ink: 0xF2E8DF, ink4: 0xB09C8F, accent: 0xF0705A, dark: true, accentContrast: 0x1B0C08, hot: 0xFFA07A)),
        AppTheme(id: "inkwash", name: "水墨", blurb: "只有墨色與紙色，重點才用朱紅。", group: .dayacre,
                 light: derive(bg: 0xF5F4F0, surface: 0xFDFCF9, sunk: 0xE9E7E1, ink: 0x1C1C1A, ink4: 0x66655F, accent: 0x33332F, dark: false),
                 dark: derive(bg: 0x121211, surface: 0x1B1B19, sunk: 0x262624, ink: 0xECEBE6, ink4: 0xA3A29B, accent: 0xD8D6CE, dark: true, accentContrast: 0x121211),
                 monochrome: true),
    ]

    // MARK: 夜光系列

    private static let nightSeries: [AppTheme] = [
        AppTheme(id: "neon", name: "霓虹", blurb: "深紫夜色配霓虹粉，最亮眼的一套。", group: .night, light: nil,
                 dark: derive(bg: 0x0D0B1A, surface: 0x16132B, sunk: 0x211C3F, ink: 0xF1ECFF, ink4: 0x9D93C4, accent: 0xFF4FAE, dark: true, accentContrast: 0x1A0A1F),
                 card: .glow, backdrop: .glow),
        AppTheme(id: "aurora", name: "極光", blurb: "墨綠夜空裡的極光綠。", group: .night, light: nil,
                 dark: derive(bg: 0x07141A, surface: 0x0D1F27, sunk: 0x142B35, ink: 0xE3F4F1, ink4: 0x86A8A6, accent: 0x3DE0B0, dark: true, accentContrast: 0x07141A),
                 card: .glow, backdrop: .glow),
        AppTheme(id: "carbon", name: "碳纖螢綠", blurb: "碳纖格紋配螢光綠，呼應 App 圖示。", group: .night, light: nil,
                 dark: derive(bg: 0x141414, surface: 0x1D1D1D, sunk: 0x262626, ink: 0xF2F2F2, ink4: 0x9A9A9A, accent: 0xC6FF00, dark: true, accentContrast: 0x101010),
                 card: .glow, backdrop: .grid),
        AppTheme(id: "ops", name: "主控室", blurb: "青色顯示器配細網格。", group: .night, light: nil,
                 dark: derive(bg: 0x05141A, surface: 0x0B2027, sunk: 0x102B34, ink: 0xE3F6F8, ink4: 0x7FA6AE, accent: 0x3EE8F2, dark: true, accentContrast: 0x04161B, hot: 0xFF7A59, amber: 0xF5C451),
                 card: .glow, backdrop: .grid),
        AppTheme(id: "abyss", name: "深海", blurb: "深海藍黑配螢光綠。", group: .night, light: nil,
                 dark: derive(bg: 0x030B14, surface: 0x081624, sunk: 0x0E2133, ink: 0xDCEBF5, ink4: 0x7C98B0, accent: 0x4BE39A, dark: true, accentContrast: 0x03130C),
                 card: .glow, backdrop: .grid),
        AppTheme(id: "nightops", name: "夜航紅", blurb: "座艙夜燈的暗紅，深夜看不刺眼。", group: .night, light: nil,
                 dark: derive(bg: 0x0A0505, surface: 0x150A09, sunk: 0x1F100E, ink: 0xF0C8BF, ink4: 0xB07F76, accent: 0xFF5A4A, dark: true, accentContrast: 0x1A0706, hot: 0xF2A35E, amber: 0xE6B17A, good: 0xD9B38C),
                 backdrop: .glow, monochrome: true),
        AppTheme(id: "midnight", name: "午夜金", blurb: "深海軍藍底，配一點金。", group: .night, light: nil,
                 dark: derive(bg: 0x0B1026, surface: 0x131A36, sunk: 0x1C2547, ink: 0xE8ECF8, ink4: 0x8F9ABF, accent: 0xF2C14E, dark: true, accentContrast: 0x0B1026),
                 card: .elevated, backdrop: .glow),
        AppTheme(id: "rose", name: "玫瑰夜", blurb: "暖黑底配玫瑰粉，柔和的深色。", group: .night, light: nil,
                 dark: derive(bg: 0x1A1114, surface: 0x25181D, sunk: 0x332128, ink: 0xF8ECEF, ink4: 0xBBA1A9, accent: 0xF29CB0, dark: true, accentContrast: 0x1A1114),
                 card: .elevated, backdrop: .glow),
        AppTheme(id: "amber", name: "琥珀深色", blurb: "深棕底配琥珀金，夜間暖色。", group: .night, light: nil,
                 dark: derive(bg: 0x1B1611, surface: 0x262019, sunk: 0x332A20, ink: 0xF5EEE3, ink4: 0xB8A88F, accent: 0xF0B429, dark: true, accentContrast: 0x1B1611),
                 backdrop: .glow),
        AppTheme(id: "graphite", name: "石墨橘", blurb: "中性深灰配亮橘，俐落的工具感。", group: .night, light: nil,
                 dark: derive(bg: 0x1C1C1E, surface: 0x2A2A2D, sunk: 0x38383C, ink: 0xF2F2F7, ink4: 0xA1A1A8, accent: 0xFF9F0A, dark: true, accentContrast: 0x1C1C1E, hot: 0xFF7B66),
                 card: .elevated),
    ]

    // MARK: 經典

    private static let classics: [AppTheme] = [
        AppTheme(id: "paper", name: "宣紙米白", blurb: "溫暖紙感，長文閱讀不刺眼。", group: .classic,
                 light: derive(bg: 0xF7F1E3, surface: 0xFFFBF2, sunk: 0xEFE6D2, ink: 0x2B2418, ink4: 0x716550, accent: 0x9A4F2A, dark: false),
                 dark: nil),
        AppTheme(id: "newsprint", name: "報紙", blurb: "新聞紙的灰白，配報頭紅。", group: .classic,
                 light: derive(bg: 0xF2F0EA, surface: 0xFBFAF6, sunk: 0xE7E4DB, ink: 0x161616, ink4: 0x66635B, accent: 0xB3121D, dark: false),
                 dark: nil),
        AppTheme(id: "sepia", name: "復古棕", blurb: "舊書般的棕色調。", group: .classic,
                 light: derive(bg: 0xF4ECDC, surface: 0xFBF5E8, sunk: 0xEADFC8, ink: 0x3A2E1E, ink4: 0x6F6049, accent: 0x7B4B1E, dark: false),
                 dark: nil),
        AppTheme(id: "mono", name: "極簡黑白", blurb: "只留黑白灰，把顏色讓給內容。", group: .classic,
                 light: derive(bg: 0xF6F6F4, surface: 0xFFFFFF, sunk: 0xEBEBE8, ink: 0x111111, ink4: 0x676767, accent: 0x1A1A1A, dark: false),
                 dark: derive(bg: 0x0E0E0E, surface: 0x181818, sunk: 0x242424, ink: 0xF2F2F2, ink4: 0x9C9C9C, accent: 0xE8E8E8, dark: true, accentContrast: 0x111111),
                 monochrome: true),
        AppTheme(id: "ink", name: "墨色純黑", blurb: "OLED 友善的純黑底。", group: .classic, light: nil,
                 dark: derive(bg: 0x000000, surface: 0x0F0F0F, sunk: 0x1A1A1A, ink: 0xF5F5F5, ink4: 0x9E9E9E, accent: 0x5AC8FA, dark: true, accentContrast: 0x000000)),
        AppTheme(id: "navy", name: "海軍藍", blurb: "深海軍藍，深色時配黃銅金。", group: .classic,
                 light: derive(bg: 0xF2F5FA, surface: 0xFFFFFF, sunk: 0xE3E9F2, ink: 0x10203A, ink4: 0x566784, accent: 0x1D3F7A, dark: false),
                 dark: derive(bg: 0x08111F, surface: 0x0F1B2E, sunk: 0x17263D, ink: 0xE8EEF7, ink4: 0x8FA2BE, accent: 0xE0B64F, dark: true, accentContrast: 0x08111F),
                 card: .elevated),
        AppTheme(id: "ocean", name: "海藍", blurb: "清爽的藍色系。", group: .classic,
                 light: derive(bg: 0xF3F7FB, surface: 0xFFFFFF, sunk: 0xE6EEF6, ink: 0x14213D, ink4: 0x5B6B82, accent: 0x1A64A8, dark: false),
                 dark: derive(bg: 0x0B1620, surface: 0x12202D, sunk: 0x1A2B3B, ink: 0xE6EEF6, ink4: 0x8FA3B8, accent: 0x5AA9F0, dark: true, accentContrast: 0x0B1620)),
        AppTheme(id: "forest", name: "森林", blurb: "沉穩的綠與木色。", group: .classic,
                 light: derive(bg: 0xF2F6F0, surface: 0xFFFFFF, sunk: 0xE4ECE0, ink: 0x1E2A1F, ink4: 0x586857, accent: 0x29722F, dark: false),
                 dark: derive(bg: 0x0F1A12, surface: 0x16251A, sunk: 0x1F3124, ink: 0xE8F0E8, ink4: 0x94A896, accent: 0x66BB6A, dark: true, accentContrast: 0x0F1A12)),
        AppTheme(id: "sunset", name: "晚霞橘", blurb: "暖橘強調色。", group: .classic,
                 light: derive(bg: 0xFFF8F2, surface: 0xFFFFFF, sunk: 0xFCEBDD, ink: 0x2B1D14, ink4: 0x7D6454, accent: 0xB54407, dark: false),
                 dark: derive(bg: 0x1A110B, surface: 0x251912, sunk: 0x33231A, ink: 0xF7ECE4, ink4: 0xB39A89, accent: 0xFF8A3D, dark: true, accentContrast: 0x1A110B)),
        AppTheme(id: "sakura", name: "櫻粉", blurb: "柔和粉色。", group: .classic,
                 light: derive(bg: 0xFFF5F8, surface: 0xFFFFFF, sunk: 0xFCE4EC, ink: 0x33222A, ink4: 0x7A5F6B, accent: 0xC2255C, dark: false),
                 dark: nil),
        AppTheme(id: "lavender", name: "薰衣草", blurb: "紫色系，夜間閱讀柔和。", group: .classic,
                 light: derive(bg: 0xF7F4FC, surface: 0xFFFFFF, sunk: 0xECE6F7, ink: 0x241B33, ink4: 0x695E7E, accent: 0x6741B5, dark: false),
                 dark: derive(bg: 0x130F1C, surface: 0x1C1628, sunk: 0x271F36, ink: 0xEFE9F7, ink4: 0xA498B8, accent: 0xB197F5, dark: true, accentContrast: 0x130F1C)),
        AppTheme(id: "nord", name: "北歐灰藍", blurb: "低飽和灰藍，深色工程師風。", group: .classic, light: nil,
                 dark: derive(bg: 0x2E3440, surface: 0x3B4252, sunk: 0x434C5E, ink: 0xECEFF4, ink4: 0xB7C0D1, accent: 0x9CCFDD, dark: true, accentContrast: 0x2E3440, hot: 0xF0978A)),
        AppTheme(id: "mint", name: "薄荷", blurb: "淡青綠底，清涼感。", group: .classic,
                 light: derive(bg: 0xEFFBF6, surface: 0xFFFFFF, sunk: 0xDDF3EA, ink: 0x14302A, ink4: 0x557268, accent: 0x0B7A5C, dark: false),
                 dark: nil),
        AppTheme(id: "highcontrast", name: "高對比", blurb: "黑白高對比，大字閱讀友善。", group: .classic,
                 light: derive(bg: 0xFFFFFF, surface: 0xFFFFFF, sunk: 0xEEEEEE, ink: 0x000000, ink4: 0x333333, accent: 0x0000CC, dark: false, line: 0x000000),
                 dark: derive(bg: 0x000000, surface: 0x000000, sunk: 0x111111, ink: 0xFFFFFF, ink4: 0xDDDDDD, accent: 0xFFFF00, dark: true, accentContrast: 0x000000, line: 0xFFFFFF),
                 monochrome: true),
    ]
}
