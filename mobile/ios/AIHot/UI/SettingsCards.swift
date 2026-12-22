import SwiftUI

// 設定用的卡片：區塊、列、圖示方塊。

/// 設定列前面的圖示方塊（跟著主題的強調色）。
struct IconTile: View {
    @Environment(\.palette) private var palette
    let systemName: String
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(palette.accent)
            .frame(width: size, height: size)
            .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// 設定區塊：小標題、一張圓角卡片（裡面放 SettingsRow）、選填的說明文字。
struct SettingsCard<Content: View>: View {
    @Environment(\.palette) private var palette
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(AppFont.ui(13, .semibold)).foregroundStyle(palette.text3).padding(.horizontal, 4)
            }
            VStack(spacing: 0) { content() }
                .cardSurface()
            if let footer {
                Text(footer).font(AppFont.ui(12)).lineSpacing(3).foregroundStyle(palette.text4).padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 設定卡片裡的一列：圖示、標題、右側內容、選填的箭頭。最後一列把 divider 設成 false。
struct SettingsRow<Trailing: View>: View {
    @Environment(\.palette) private var palette
    let icon: String
    let title: String
    var divider = true
    var chevron = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon)
            Text(title).font(AppFont.ui(15.5)).foregroundStyle(palette.text).lineLimit(1)
            Spacer(minLength: 8)
            trailing()
            if chevron {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text4)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.leading, 56) }
        }
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(icon: String, title: String, divider: Bool = true, chevron: Bool = false) {
        self.init(icon: icon, title: title, divider: divider, chevron: chevron) { EmptyView() }
    }
}

/// 設定列右側的灰字。
struct SettingsValue: View {
    @Environment(\.palette) private var palette
    let text: String
    var body: some View {
        Text(text).font(AppFont.ui(14.5)).foregroundStyle(palette.text4).lineLimit(1)
    }
}
