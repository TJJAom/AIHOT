import SwiftUI

// 1.1.0 加的共用小元件：按壓回饋、頂欄圖示鈕、評分環、骨架載入、設定卡片。

// MARK: 按壓回饋

/// 卡片按下時微縮、變淡，放開彈回。
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

extension View {
    /// 站上的卡片底：圓角、細框。
    func cardSurface(_ palette: AppTheme.Palette, radius: CGFloat = 12) -> some View {
        background(palette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
    }
}

/// 帶陰影的卡片底，當背景用。陰影畫在底色形狀上；直接對整張卡片加 `.shadow`，卡片裡每一行字也會各自出現影子。
struct RaisedCard: View {
    let fill: Color
    var radius: CGFloat = 12
    let shadow: Color
    let blur: CGFloat
    var y: CGFloat = 0

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill)
            .shadow(color: shadow, radius: blur, y: y)
    }
}

// MARK: 長按選單

/// 長按列表卡片的選單：收藏、標為已讀／未讀、播報這一則、分享連結。
struct FeedContextMenu: ViewModifier {
    @Environment(FavoritesStore.self) private var favorites
    @Environment(ReadStore.self) private var readStore
    @Environment(SpeechPlayer.self) private var speech
    let item: FeedItem

    func body(content: Content) -> some View {
        content.contextMenu {
            let saved = favorites.contains(item.id)
            let read = readStore.ids.contains(item.id)
            Button {
                favorites.toggle(item: item)
            } label: {
                Label(saved ? "取消收藏" : "收藏", systemImage: saved ? "bookmark.slash" : "bookmark")
            }
            Button {
                // 手動標記不算進閱讀足跡，只有真的點開文章才算。
                if read { readStore.markUnread(item.id) } else { readStore.markRead(item.id, counted: false) }
            } label: {
                Label(read ? "標為未讀" : "標為已讀", systemImage: read ? "circle" : "checkmark.circle")
            }
            Button {
                speech.play(SpeechQueue.featured([item]), title: "單則播報", source: "card:\(item.id)")
            } label: {
                Label("播報這一則", systemImage: "headphones")
            }
            ShareLink(item: AppConfig.webURL(forItem: item.id)) {
                Label("分享連結", systemImage: "square.and.arrow.up")
            }
        }
    }
}

extension View {
    func feedContextMenu(_ item: FeedItem) -> some View { modifier(FeedContextMenu(item: item)) }
}

// MARK: 頂欄圖示鈕

/// 分頁頂欄右側的圓形圖示鈕；active 時以強調色填滿。
struct HeaderIconButton: View {
    @Environment(\.palette) private var palette
    let systemName: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? palette.accentContrast : palette.text2)
                .frame(width: 34, height: 34)
                .background(active ? palette.accent : palette.sunk, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: 評分環

/// AI 評分環：一圈進度加中間的分數，分級顏色與 ScoreLabel 相同（85+ 暖紅、70+ 強調色、其餘灰）。
struct ScoreRing: View {
    @Environment(\.palette) private var palette
    let score: Int
    var size: CGFloat = 64
    @State private var shown = false

    var body: some View {
        let color: Color = score >= 85 ? palette.hot : score >= 70 ? palette.accent : palette.text4
        let fraction = CGFloat(min(100, max(0, score))) / 100
        ZStack {
            Circle().stroke(palette.lineSoft, lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: shown ? fraction : 0)
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)").font(.system(size: size * 0.36, weight: .black)).monospacedDigit().foregroundStyle(color)
                Text("AI 評分").font(.system(size: size * 0.13, weight: .medium)).foregroundStyle(palette.text4)
            }
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AI 評分 \(score)")
    }
}

// MARK: 骨架載入

/// 首次載入時的骨架卡片：幾個灰塊，加一道由左掃到右的亮帶。
struct SkeletonFeed: View {
    @Environment(\.palette) private var palette
    var count = 4
    @State private var phase: CGFloat = 0

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { i in
                card(short: i % 2 == 1)
            }
        }
        .padding(.horizontal, 16)
        .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("載入中")
    }

    private func card(short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                block(width: 84, height: 10)
                Spacer()
                block(width: 30, height: 16)
            }
            block(width: nil, height: 16)
            block(width: short ? 150 : 230, height: 16)
            block(width: nil, height: 11)
            block(width: 190, height: 11)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { sweep }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
    }

    /// 亮帶用卡片自己的底色：掃過灰塊時才看得出來，卡片留白處不受影響。
    private var sweep: some View {
        GeometryReader { geo in
            LinearGradient(colors: [palette.surface.opacity(0), palette.surface.opacity(0.75), palette.surface.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.45)
                .offset(x: (phase * 1.6 - 0.5) * geo.size.width)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .allowsHitTesting(false)
    }

    private func block(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(palette.sunk)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

// MARK: 設定卡片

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
                .cardSurface(palette, radius: 14)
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
