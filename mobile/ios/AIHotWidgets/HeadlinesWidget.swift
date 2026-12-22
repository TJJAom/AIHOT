import SwiftUI
import WidgetKit

/// 今日精選小工具。畫面在 HeadlinesContent.swift。
struct HeadlinesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HeadlinesWidget", provider: HeadlinesProvider()) { entry in
            HeadlinesWidgetView(entry: entry)
        }
        .configurationDisplayName("今日精選")
        .description("最新的幾則精選，點一則直接打開。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

private struct HeadlinesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: HeadlinesEntry

    /// 小的和鎖定畫面的只有一則，整塊都是那一則；中、大的每一列各自有連結，點空白處只打開 App。
    private var url: URL? {
        guard !entry.isSample, family != .systemMedium, family != .systemLarge, let first = entry.cards.first else { return nil }
        return DeepLink.item(id: first.item.id).url
    }

    var body: some View {
        HeadlinesContent(entry: entry, family: family)
            .containerBackground(for: .widget) { WidgetColors(scheme).background }
            .widgetURL(url)
    }
}

struct HeadlinesProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeadlinesEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (HeadlinesEntry) -> Void) {
        // 小工具選單裡的預覽也顯示真的標題；一時讀不到才用範例。
        let preview = context.isPreview
        Task {
            let cards = await WidgetAPI.timeline(timeout: preview ? WidgetAPI.previewTimeout : 15)
            completion(cards == nil && preview ? .sample : HeadlinesEntry(date: Date(), cards: cards ?? []))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeadlinesEntry>) -> Void) {
        Task {
            let cards = await WidgetAPI.timeline()
            let next = Date().addingTimeInterval(cards == nil ? 15 * 60 : 30 * 60)
            completion(Timeline(entries: [HeadlinesEntry(date: Date(), cards: cards ?? [])], policy: .after(next)))
        }
    }
}
