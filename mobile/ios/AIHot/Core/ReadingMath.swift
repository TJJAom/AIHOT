import Foundation

/// 閱讀足跡的計算（純函式，方便測試）。日期一律用台灣日期鍵「2026-12-22」。
enum ReadingMath {
    /// 連續閱讀天數：從今天往回數，每天至少讀一篇；今天還沒讀就從昨天起算。
    static func streak(daily: [String: Int], today: String) -> Int {
        var day = (daily[today] ?? 0) > 0 ? today : DateText.addDays(today, -1)
        var n = 0
        while (daily[day] ?? 0) > 0, n < 3650 {
            n += 1
            day = DateText.addDays(day, -1)
        }
        return n
    }

    /// 最近 n 天（舊到新）每天讀了幾篇。
    static func lastDays(_ n: Int, daily: [String: Int], today: String) -> [(day: String, count: Int)] {
        (0..<max(0, n)).reversed().map { offset in
            let day = DateText.addDays(today, -offset)
            return (day: day, count: daily[day] ?? 0)
        }
    }

    /// 只留最近 keep 天的紀錄。
    static func pruned(_ daily: [String: Int], today: String, keep: Int = 120) -> [String: Int] {
        let cutoff = DateText.addDays(today, -keep)
        return daily.filter { $0.key >= cutoff }
    }

    /// 讀完大約幾分鐘：中文一分鐘約 450 個字，至少 1 分鐘。
    static func minutes(characters: Int) -> Int {
        max(1, Int((Double(characters) / 450).rounded()))
    }

    /// 最常讀的類別（多到少；同數依名稱排，結果穩定）。
    static func topCategories(_ counts: [String: Int], limit: Int = 3) -> [(key: String, count: Int)] {
        counts.filter { $0.value > 0 }
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(limit)
            .map { (key: $0.key, count: $0.value) }
    }
}
