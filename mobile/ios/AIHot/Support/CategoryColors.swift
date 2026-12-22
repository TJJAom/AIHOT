import SwiftUI

// 六個分類各自的代表色，淺色底與深色底各一個。App（卡片上的分類小標、時間軸的節點）與桌面小工具共用。

extension Category {
    func color(dark: Bool) -> Color {
        switch self {
        case .aiModels: Color(hex: dark ? 0xB7A0F2 : 0x6A4BA3)
        case .aiProducts: Color(hex: dark ? 0x45C9D3 : 0x176B75)
        case .industry: Color(hex: dark ? 0x74B4F5 : 0x1E63B0)
        case .paper: Color(hex: dark ? 0xF0A55C : 0xA5580F)
        case .tip: Color(hex: dark ? 0x6FCB92 : 0x2B7A4B)
        case .opinion: Color(hex: dark ? 0xF283AB : 0xA3275A)
        }
    }
}
