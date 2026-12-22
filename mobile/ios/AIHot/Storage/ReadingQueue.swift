import Foundation
import Observation

/// 接著讀：記下使用者正在看的那份列表（精選、全部、主題、收藏、日報），文章頁底下就能接「下一則」。只在這次啟動裡。
@Observable
final class ReadingQueue {
    struct Entry: Identifiable, Hashable {
        let id: String
        let title: String
        let source: String
    }

    private(set) var entries: [Entry] = []

    func set(_ items: [FeedItem]) {
        set(entries: items.map { Entry(id: $0.id, title: $0.title, source: $0.source.name) })
    }

    /// 一期日報、週報或月報裡點得進去的文章，照版面順序：頭條、各版、快訊。
    func set(_ report: ReportDetail) {
        var seen = Set<String>()
        let lead = leadStoryOf(report).map { [$0] } ?? []
        set(entries: (lead + pagesOf(report).flatMap(\.items) + report.flashes).compactMap { citation in
            guard citation.available, let id = citation.itemId, seen.insert(id).inserted else { return nil }
            return Entry(id: id, title: citation.title, source: citation.sourceName)
        })
    }

    func set(entries next: [Entry]) {
        if next != entries { entries = next }
    }

    /// 列表裡排在這一篇後面、而且符合條件的第一篇。
    func next(after id: String, where allowed: (Entry) -> Bool = { _ in true }) -> Entry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        return entries[(index + 1)...].first(where: allowed)
    }
}
