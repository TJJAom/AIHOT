import SwiftUI
import WidgetKit

// 今日精選小工具的內容：最新的幾則精選，分類色點、標題、來源與時間。

struct HeadlinesEntry: TimelineEntry {
    let date: Date
    let cards: [TimelineCard]
    /// 示意內容：畫面上寫「範例」，不能點。
    var isSample = false
}

struct HeadlinesContent: View {
    @Environment(\.colorScheme) private var scheme
    let entry: HeadlinesEntry
    let family: WidgetFamily

    private var colors: WidgetColors { WidgetColors(scheme) }
    private var first: TimelineCard? { entry.cards.first }

    var body: some View {
        switch family {
        case .systemSmall: small
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(first.map { "精選：\($0.item.title)" } ?? "\(AppCopy.name)精選")
        default: list
        }
    }

    // MARK: 主畫面

    /// 小：最新的一則。
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(colors.category(first?.item.category)).frame(width: 7, height: 7)
                Text(Category.label(for: first?.item.category) ?? "精選")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(colors.category(first?.item.category))
                Spacer(minLength: 4)
                Text(entry.isSample ? "範例" : "精選").font(.system(size: 11)).foregroundStyle(colors.text4)
            }
            if let first {
                Text(first.item.title)
                    .font(.system(size: 15, weight: .bold)).lineSpacing(2)
                    .foregroundStyle(colors.text)
                    .lineLimit(5).minimumScaleFactor(0.85)
                    .padding(.top, 8)
                Spacer(minLength: 4)
                Text(entry.isSample ? "來源 · 時間" : "\(first.item.source.name) · \(DateText.time(first.anchorAt))")
                    .font(.system(size: 11)).foregroundStyle(colors.text4).lineLimit(1)
            } else {
                WidgetEmpty(colors: colors)
            }
        }
    }

    /// 中：兩則；大：五則。
    private var list: some View {
        let large = family == .systemLarge
        let shown = Array(entry.cards.prefix(large ? 5 : 2))
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "精選", trailing: entry.isSample ? "範例" : DateText.monthDay(DateText.todayKey), colors: colors)
                .padding(.bottom, large ? 8 : 5)
            if shown.isEmpty {
                WidgetEmpty(colors: colors)
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.key) { index, card in
                    if index > 0 { Rectangle().fill(colors.line).frame(height: 1) }
                    if !entry.isSample, let url = DeepLink.item(id: card.item.id).url {
                        Link(destination: url) { row(card, large: large) }
                    } else {
                        row(card, large: large)
                    }
                }
            }
        }
    }

    private func row(_ card: TimelineCard, large: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(colors.category(card.item.category))
                .frame(width: 7, height: 7)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(colors.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(caption(card)).font(.system(size: 11)).foregroundStyle(colors.text4).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, large ? 7 : 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 「模型 · OpenAI News · 12:34」；示意內容只寫分類。
    private func caption(_ card: TimelineCard) -> String {
        [Category.label(for: card.item.category), entry.isSample ? nil : card.item.source.name, entry.isSample ? nil : DateText.time(card.anchorAt)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    // MARK: 鎖定畫面

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(first.map { "精選 · \(entry.isSample ? "範例" : DateText.time($0.anchorAt))" } ?? "\(AppCopy.name)精選")
                .font(.system(size: 12, weight: .semibold)).widgetAccentable()
            Text(first?.item.title ?? "還沒有內容")
                .font(.system(size: 14, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension HeadlinesEntry {
    /// 讀不到真的標題時，小工具選單裡的預覽用這一份。不寫像新聞的假標題，也不掛媒體名稱。
    static let sample = HeadlinesEntry(date: Date(), cards: zip(Category.allCases, [
        "這裡會顯示最新的精選標題",
        "點一則就直接打開那篇文章",
        "色點代表分類，和 App 裡一樣",
        "大約每半小時更新一次",
        "連不上時先顯示上一次的內容",
    ]).map { category, title in
        TimelineCard(key: "sample-\(category.rawValue)", anchorAt: "2026-12-20T00:30:00.000Z",
                     item: FeedItem(id: category.rawValue, title: title, summary: nil, reason: nil, source: SourceRef(name: "範例"),
                                    publishedAt: nil, timelineAt: "2026-12-20T00:30:00.000Z", category: category.rawValue, tags: [],
                                    score: 80, selected: true, channel: "news", x: nil, sameEvent: nil),
                     group: nil)
    }, isSample: true)
}
