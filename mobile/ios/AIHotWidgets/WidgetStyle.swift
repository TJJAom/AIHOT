import SwiftUI

// 小工具共用的配色與小元件。App 裡的「小工具與 Siri」頁也用這些畫預覽。

/// 小工具的配色：網站預設的那一套，跟著系統的淺色、深色。
struct WidgetColors {
    let dark: Bool

    init(_ scheme: ColorScheme) { dark = scheme == .dark }

    var background: Color { Color(hex: dark ? 0x13191C : 0xFAF9F6) }
    var text: Color { Color(hex: dark ? 0xE7ECEB : 0x202A30) }
    var text4: Color { Color(hex: dark ? 0x89979D : 0x657176) }
    var accent: Color { Color(hex: dark ? 0x12CCD8 : 0x176B75) }
    var hot: Color { Color(hex: dark ? 0xD86A52 : 0xB3402A) }
    var amber: Color { Color(hex: dark ? 0xD3B26A : 0x7C5A24) }
    var line: Color { dark ? Color.white.opacity(0.08) : Color(hex: 0xDFE4E1) }

    func category(_ key: String?) -> Color {
        key.flatMap(Category.init(rawValue:))?.color(dark: dark) ?? text4
    }

    /// 名次的顏色，和 App 裡的熱點榜一樣。
    func rank(_ index: Int) -> Color {
        switch index {
        case 0: hot
        case 1: amber
        case 2: amber.opacity(0.78)
        default: text4
        }
    }
}

/// 小工具最上面那一行：「日耕 精選 …… 12月22日」。
struct WidgetHeader: View {
    let title: String
    let trailing: String
    let colors: WidgetColors

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(AppCopy.name).font(.system(size: 12.5, weight: .heavy)).foregroundStyle(colors.text)
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(colors.accent)
            Spacer(minLength: 4)
            Text(trailing).font(.system(size: 11)).foregroundStyle(colors.text4)
        }
        .lineLimit(1)
    }
}

/// 還沒讀到資料時的一句話。
struct WidgetEmpty: View {
    let colors: WidgetColors

    var body: some View {
        Text("還沒有內容，點一下打開 App。")
            .font(.system(size: 13)).foregroundStyle(colors.text4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
