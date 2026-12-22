import SwiftUI
import WidgetKit

// 熱點榜小工具的內容：過去 48 小時大家在討論什麼，名次、標題和熱度。

struct HotWidgetEntry: TimelineEntry {
    struct Row: Identifiable {
        let rank: Int
        let title: String
        let heat: Double
        /// 事件頁的代號；示意內容沒有。
        let story: String?
        var id: Int { rank }
    }

    let date: Date
    let rows: [Row]
    /// 榜單算出來的時間（「14:10」）。
    let updated: String
    /// 示意內容：畫面上寫「範例」，不能點。
    var isSample = false
}

struct HotContent: View {
    @Environment(\.colorScheme) private var scheme
    let entry: HotWidgetEntry
    let family: WidgetFamily

    private var colors: WidgetColors { WidgetColors(scheme) }
    private var trailing: String { entry.isSample ? "範例" : entry.updated }

    var body: some View {
        switch family {
        case .systemSmall: small
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(entry.rows.first.map { "熱點：\($0.title)" } ?? "\(AppCopy.name)熱點榜")
        default: list
        }
    }

    // MARK: 主畫面

    /// 小：前三名。
    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Circle().fill(colors.hot).frame(width: 7, height: 7)
                Text("熱點榜").font(.system(size: 12, weight: .semibold)).foregroundStyle(colors.hot)
                Spacer(minLength: 4)
                Text(trailing).font(.system(size: 11)).foregroundStyle(colors.text4)
            }
            if entry.rows.isEmpty {
                WidgetEmpty(colors: colors)
            } else {
                ForEach(Array(entry.rows.prefix(3).enumerated()), id: \.element.id) { index, row in
                    HStack(alignment: .top, spacing: 6) {
                        rank(row, index: index, size: 13).frame(width: 12, alignment: .leading)
                        Text(row.title)
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(colors.text)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    /// 中：前四名，一行一則；大：前六名，標題最多兩行、底下帶熱度條。
    private var list: some View {
        let large = family == .systemLarge
        let shown = Array(entry.rows.prefix(large ? 6 : 4))
        let peak = max(1, entry.rows.map(\.heat).max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "熱點榜", trailing: trailing, colors: colors)
                .padding(.bottom, large ? 8 : 4)
            if shown.isEmpty {
                WidgetEmpty(colors: colors)
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, row in
                    if let url = row.story.flatMap({ DeepLink.story(publicId: $0).url }) {
                        Link(destination: url) { line(row, index: index, peak: peak, large: large) }
                    } else {
                        line(row, index: index, peak: peak, large: large)
                    }
                }
            }
        }
    }

    private func line(_ row: HotWidgetEntry.Row, index: Int, peak: Double, large: Bool) -> some View {
        HStack(alignment: large ? .top : .center, spacing: 9) {
            rank(row, index: index, size: large ? 17 : 14).frame(width: 16, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(row.title)
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(colors.text)
                    .lineLimit(large ? 2 : 1)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if large {
                    GeometryReader { geo in
                        Capsule().fill(colors.rank(index).opacity(index < 3 ? 0.85 : 0.45))
                            .frame(width: geo.size.width * CGFloat(min(1, max(0.04, row.heat / peak))))
                    }
                    .frame(height: 3)
                }
            }
            Spacer(minLength: 4)
            Text("\(Int(row.heat.rounded()))")
                .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(colors.text4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: large ? .topLeading : .leading)
    }

    private func rank(_ row: HotWidgetEntry.Row, index: Int, size: CGFloat) -> some View {
        Text("\(row.rank)")
            .font(.system(size: size, weight: .black, design: .rounded)).monospacedDigit()
            .foregroundStyle(colors.rank(index))
    }

    // MARK: 鎖定畫面

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("熱點榜").font(.system(size: 12, weight: .semibold)).widgetAccentable()
            if entry.rows.isEmpty {
                Text("還沒有內容").font(.system(size: 13))
            }
            ForEach(entry.rows.prefix(2)) { row in
                Text("\(row.rank)  \(row.title)").font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension HotWidgetEntry {
    init(_ hot: HotResponse?) {
        self.init(date: Date(),
                  rows: (hot?.entries ?? []).prefix(8).map { Row(rank: $0.rank, title: $0.story.title, heat: $0.heat, story: $0.story.publicId) },
                  updated: DateText.time(hot?.computedAt))
    }

    /// 讀不到真的榜單時，小工具選單裡的預覽用這一份。
    static let sample = HotWidgetEntry(date: Date(), rows: [
        Row(rank: 1, title: "這裡會顯示現在最熱的事件", heat: 17, story: nil),
        Row(rank: 2, title: "右邊的數字是熱度", heat: 14, story: nil),
        Row(rank: 3, title: "點一則就直接打開那個事件", heat: 12, story: nil),
        Row(rank: 4, title: "大約每半小時更新一次", heat: 9, story: nil),
        Row(rank: 5, title: "名次顏色和 App 裡一樣", heat: 7, story: nil),
        Row(rank: 6, title: "連不上時先顯示上一次的內容", heat: 5, story: nil),
    ], updated: "", isSample: true)
}
