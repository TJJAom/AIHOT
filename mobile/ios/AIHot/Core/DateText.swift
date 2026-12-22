import Foundation

// App 與桌面小工具共用的日期文字；只用 Foundation。

// MARK: 日期（網站以 +08:00 為準；台灣同時區）

enum DateText {
    static let zone = TimeZone(identifier: "Asia/Taipei")!
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let isoNoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_Hant_TW"); f.timeZone = zone; f.dateFormat = format; return f
    }
    private static let dayKeyF = formatter("yyyy-MM-dd")
    private static let timeF = formatter("HH:mm")
    private static let fullF = formatter("yyyy年M月d日 HH:mm")
    private static let keyParser: DateFormatter = {
        let f = formatter("yyyy-MM-dd"); f.isLenient = false; return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s else { return nil }
        return iso.date(from: s) ?? isoNoFraction.date(from: s)
    }

    /// ISO 時間 → 台灣日期鍵「2026-11-04」。
    static func dayKey(_ s: String) -> String {
        guard let d = parse(s) else { return String(s.prefix(10)) }
        return dayKeyF.string(from: d)
    }

    static func dayKey(_ date: Date) -> String { dayKeyF.string(from: date) }

    static var todayKey: String { dayKey(Date()) }

    /// 日期鍵加減天數：「2026-12-22」加 -1 得「2026-12-21」。
    static func addDays(_ key: String, _ delta: Int) -> String {
        guard let d = keyParser.date(from: key) else { return key }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        guard let n = cal.date(byAdding: .day, value: delta, to: d) else { return key }
        return dayKeyF.string(from: n)
    }

    /// 「04:37」
    static func time(_ s: String?) -> String {
        guard let d = parse(s) else { return "" }
        return timeF.string(from: d)
    }

    static func full(_ s: String?) -> String {
        guard let d = parse(s) else { return "" }
        return fullF.string(from: d)
    }

    /// 「11月4日」；跨年時帶年份「2025年12月31日」。
    static func monthDay(_ key: String, today: String = todayKey) -> String {
        let p = key.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return key }
        let sameYear = key.prefix(4) == today.prefix(4)
        return sameYear ? "\(m)月\(d)日" : "\(p[0])年\(m)月\(d)日"
    }

    /// 「星期三」
    static func weekday(_ key: String) -> String {
        guard let d = keyParser.date(from: key) else { return "" }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        return ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"][cal.component(.weekday, from: d) - 1]
    }

    /// 「週三」
    static func weekdayShort(_ key: String) -> String {
        weekday(key).replacingOccurrences(of: "星期", with: "週")
    }

    /// 「2026 年 11 月 3 日 · 星期二」
    static func dateLine(_ key: String) -> String {
        let p = key.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return key }
        return "\(p[0]) 年 \(m) 月 \(d) 日 · \(weekday(key))"
    }

    static func dailyLabel(_ key: String) -> String { monthDay(key) }

    /// 「3 分鐘前」等；超過兩天給日期時間。
    static func relative(_ s: String?) -> String {
        guard let d = parse(s) else { return "" }
        let seconds = Date().timeIntervalSince(d)
        if seconds < 60 { return "剛剛" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分鐘前" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) 小時前" }
        return formatter("M月d日 HH:mm").string(from: d)
    }
}

/// 依台灣日期分組（新→舊，保留原順序）。
struct DayGroup<T> {
    var day: String
    var entries: [T]
}

func byDay<T>(_ items: [T], at: (T) -> String) -> [DayGroup<T>] {
    var out: [DayGroup<T>] = []
    for it in items {
        let day = DateText.dayKey(at(it))
        if out.last?.day == day { out[out.count - 1].entries.append(it) } else { out.append(DayGroup(day: day, entries: [it])) }
    }
    return out
}
