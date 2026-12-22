import Foundation

// 報紙的編排規則（哪一條是頭條、各版放哪些）。畫面與播報共用，所以不放在視圖檔裡。

enum ReportKind: String, CaseIterable, Identifiable {
    case daily, weekly, monthly
    var id: String { rawValue }
    var name: String { switch self { case .daily: "日報"; case .weekly: "週報"; case .monthly: "月報" } }
    var edition: String { switch self { case .daily: "每天 08:00 出刊"; case .weekly: "每週一出刊"; case .monthly: "每月 1 日出刊" } }
    var motto: String { switch self { case .daily: "AI · 每日要聞"; case .weekly: "AI · 每週綜述"; case .monthly: "AI · 每月盤點" } }
}

struct ReportPage: Identifiable {
    var id: String
    var label: String
    var summary: String?
    var items: [ReportCitation]
}

/// 同一條新聞在一期裡只算一次：有文章 id 用 id，否則用標題。
func citationKey(_ c: ReportCitation) -> String { c.itemId ?? c.title }

func leadStoryOf(_ report: ReportDetail) -> ReportCitation? {
    guard let id = report.leadItemId else { return nil }
    return report.sections.flatMap(\.items).first { $0.itemId == id && $0.available }
}

/// 各版：同一條只出現一次；頭條不在版內重複。
func pagesOf(_ report: ReportDetail) -> [ReportPage] {
    var seen = Set<String>()
    if let lead = leadStoryOf(report) { seen.insert(citationKey(lead)) }
    return report.sections.enumerated().compactMap { i, s in
        let items = s.items.filter { c in
            let k = citationKey(c)
            if seen.contains(k) { return false }
            seen.insert(k); return true
        }
        return items.isEmpty ? nil : ReportPage(id: "s-\(i + 1)", label: s.label, summary: s.summary, items: items)
    }
}

/// 一期的期別說法：「12月22日 星期二」「2026 年第 51 週」「2026 年 12 月」。
func reportPeriodText(kind: ReportKind, key: String) -> String {
    switch kind {
    case .daily: "\(DateText.monthDay(key)) \(DateText.weekday(key))"
    case .weekly: "\(key.prefix(4)) 年第 \(Int(key.suffix(2)) ?? 0) 週"
    case .monthly: "\(key.prefix(4)) 年 \(Int(key.suffix(2)) ?? 0) 月"
    }
}
