import SwiftUI
import WidgetKit

/// 我的 → 小工具與 Siri：用目前的真資料畫出每一種小工具的樣子，寫清楚怎麼加，還有可以對 Siri 說什麼。
struct WidgetGuideView: View {
    @Environment(\.palette) private var palette
    @State private var headlines = HeadlinesEntry.sample
    @State private var hot = HotWidgetEntry.sample

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                section("今日精選", note: "最新的精選，點一則直接打開。小、中、大三種。") {
                    HomePreview(family: .systemSmall) { HeadlinesContent(entry: headlines, family: .systemSmall) }
                    HomePreview(family: .systemMedium) { HeadlinesContent(entry: headlines, family: .systemMedium) }
                    HomePreview(family: .systemLarge) { HeadlinesContent(entry: headlines, family: .systemLarge) }
                }
                section("熱點榜", note: "過去 48 小時大家在討論什麼。小、中、大三種。") {
                    HomePreview(family: .systemSmall) { HotContent(entry: hot, family: .systemSmall) }
                    HomePreview(family: .systemMedium) { HotContent(entry: hot, family: .systemMedium) }
                    HomePreview(family: .systemLarge) { HotContent(entry: hot, family: .systemLarge) }
                }
                section("鎖定畫面", note: "放在時鐘下面，拿起手機就看得到。") {
                    LockPreview { HeadlinesContent(entry: headlines, family: .accessoryRectangular) }
                    LockPreview { HotContent(entry: hot, family: .accessoryRectangular) }
                }
                steps("加到主畫面", icon: "apps.iphone", lines: [
                    "長按主畫面的空白處，圖示開始晃動。",
                    "點左上角「編輯」，選「加入小工具」。",
                    "搜尋「\(AppCopy.name)」，左右滑挑大小，按「加入小工具」。",
                ])
                steps("加到鎖定畫面", icon: "lock.iphone", lines: [
                    "長按鎖定畫面，點「自訂」，選「鎖定畫面」。",
                    "點時鐘下面那一格，找到「\(AppCopy.name)」。",
                ])
                steps("對 Siri 說", icon: "mic", lines: AppCopy.siriPhrases.map { "「\($0)」" })
            }
            .padding(.top, 12).padding(.bottom, 32)
        }
        .themedBackground()
        .navigationTitle("小工具與 Siri")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        async let timeline = try? APIClient.shared.timeline(limit: 8)
        async let ranking = try? APIClient.shared.hot()
        if let cards = await timeline?.cards, !cards.isEmpty { headlines = HeadlinesEntry(date: Date(), cards: cards) }
        if let ranking = await ranking, !ranking.entries.isEmpty { hot = HotWidgetEntry(ranking) }
    }

    private func section<Content: View>(_ title: String, note: String, @ViewBuilder previews: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(AppFont.ui(18, .bold)).foregroundStyle(palette.text)
                Text(note).font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) { previews() }
                    .padding(.horizontal, 16).padding(.vertical, 6)
            }
        }
    }

    private func steps(_ title: String, icon: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                IconTile(systemName: icon)
                Text(title).font(AppFont.ui(16, .bold)).foregroundStyle(palette.text)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)").font(AppFont.figure(14)).foregroundStyle(palette.accent).frame(width: 30)
                    Text(line).font(AppFont.ui(14.5)).lineSpacing(4).foregroundStyle(palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: 16)
        .padding(.horizontal, 16)
    }
}

/// 主畫面小工具的預覽：和 6.1 吋 iPhone 上實際的大小一樣。
private struct HomePreview<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let family: WidgetFamily
    @ViewBuilder let content: () -> Content

    private var size: CGSize {
        switch family {
        case .systemSmall: CGSize(width: 158, height: 158)
        case .systemMedium: CGSize(width: 338, height: 158)
        default: CGSize(width: 338, height: 354)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content()
            .padding(16)
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .background {
                shape.fill(WidgetColors(scheme).background)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.12), radius: 6, y: 2)
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
    }
}

/// 鎖定畫面小工具的預覽：深色桌布上的白字。
private struct LockPreview<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .foregroundStyle(.white)
            .frame(width: 160, height: 72)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(LinearGradient(colors: [Color(hex: 0x24434F), Color(hex: 0x101A22)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
    }
}
