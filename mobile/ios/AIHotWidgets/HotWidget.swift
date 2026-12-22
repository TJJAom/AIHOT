import SwiftUI
import WidgetKit

/// 熱點榜小工具。畫面在 HotContent.swift。
struct HotWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HotWidget", provider: HotProvider()) { entry in
            HotWidgetView(entry: entry)
        }
        .configurationDisplayName("熱點榜")
        .description("過去 48 小時大家在討論什麼。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

private struct HotWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: HotWidgetEntry

    var body: some View {
        HotContent(entry: entry, family: family)
            .containerBackground(for: .widget) { WidgetColors(scheme).background }
            .widgetURL(DeepLink.hot.url)
    }
}

struct HotProvider: TimelineProvider {
    func placeholder(in context: Context) -> HotWidgetEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (HotWidgetEntry) -> Void) {
        let preview = context.isPreview
        Task {
            let hot = await WidgetAPI.hot(timeout: preview ? WidgetAPI.previewTimeout : 15)
            completion(hot == nil && preview ? .sample : HotWidgetEntry(hot))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HotWidgetEntry>) -> Void) {
        Task {
            let hot = await WidgetAPI.hot()
            let next = Date().addingTimeInterval(hot == nil ? 15 * 60 : 30 * 60)
            completion(Timeline(entries: [HotWidgetEntry(hot)], policy: .after(next)))
        }
    }
}
