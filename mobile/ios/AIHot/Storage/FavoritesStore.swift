import Foundation
import Observation

/// 收藏：目前只存裝置本機（Application Support/favorites.json）。帳號同步尚未核定。
@Observable
final class FavoritesStore {
    struct Entry: Codable, Identifiable, Hashable {
        var id: String
        var title: String
        var sourceName: String
        var summary: String?
        var savedAt: Date
        /// 後來才加的欄位；之前收藏的沒有分類。
        var category: String?
    }

    private(set) var entries: [Entry] = []
    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("favorites.json")
        load()
    }

    func contains(_ id: String) -> Bool { entries.contains { $0.id == id } }

    func toggle(item: FeedItem) {
        if let i = entries.firstIndex(where: { $0.id == item.id }) {
            entries.remove(at: i)
        } else {
            entries.insert(Entry(id: item.id, title: item.title, sourceName: item.source.name, summary: item.summary,
                                 savedAt: Date(), category: item.category), at: 0)
        }
        save()
    }

    func remove(id: String) {
        entries.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Entry].self, from: data) else { return }
        entries = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// 已讀記錄（本機，最多 2,000 筆）與閱讀足跡（每天讀幾篇、累計、各類別）。
@Observable
final class ReadStore {
    private(set) var ids: Set<String> = []
    private var ordered: [String] = []
    @ObservationIgnored private let defaults: UserDefaults

    /// 「只看未讀」篩選，精選與全部共用、跨啟動保留。
    var unreadOnly: Bool { didSet { defaults.set(unreadOnly, forKey: "read.unreadOnly") } }

    /// 閱讀足跡：台灣日期鍵 → 當天第一次打開的篇數（留 120 天）。開始記錄之前讀過的只算進累計。
    private(set) var daily: [String: Int] = [:]
    private(set) var total = 0
    private(set) var categories: [String: Int] = [:]

    /// 這次啟動中被標回未讀的文章：再點開不重複計入足跡。
    @ObservationIgnored private var uncounted: Set<String> = []
    /// 精選卡片的同事件分組：代表稿 → 分組裡各家的報導。只記在這次啟動裡，列表載入時更新。
    @ObservationIgnored private var groups: [String: [String]] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.array(forKey: "read.ids") as? [String] { ordered = saved; ids = Set(saved) }
        unreadOnly = defaults.bool(forKey: "read.unreadOnly")
        daily = (defaults.dictionary(forKey: "read.daily") as? [String: Int]) ?? [:]
        categories = (defaults.dictionary(forKey: "read.categories") as? [String: Int]) ?? [:]
        total = max(defaults.integer(forKey: "read.total"), ordered.count)
    }

    /// 記下精選卡片的分組成員：打開代表稿時，同一件事的其他報導一起算已讀。
    func rememberGroup(of card: TimelineCard) {
        guard let members = card.group?.memberIds, !members.isEmpty else { return }
        groups[card.item.id] = members
    }

    /// 只看未讀時這張精選卡片要不要留著：代表稿沒讀，或分組裡有還沒讀的報導（例如之後才加進來的）。
    func isUnread(_ card: TimelineCard) -> Bool {
        !ids.contains(card.item.id) || (card.group?.memberIds?.contains { !ids.contains($0) } ?? false)
    }

    /// 標成已讀；是精選分組的代表稿時，分組裡的報導一起標（足跡只算一篇）。
    /// counted=false：只記已讀（長按或整天「標為已讀」），不算進閱讀足跡。
    func markRead(_ id: String, category: String? = nil, counted: Bool = true) {
        let first = !ids.contains(id)
        var seen = Set<String>()
        let fresh = ([id] + (groups[id] ?? [])).filter { !ids.contains($0) && seen.insert($0).inserted }
        guard !fresh.isEmpty else { return }
        ids.formUnion(fresh)
        ordered.append(contentsOf: fresh)
        if ordered.count > 2000 {
            let dropped = ordered.prefix(ordered.count - 2000)
            dropped.forEach { ids.remove($0) }
            ordered = Array(ordered.suffix(2000))
        }
        defaults.set(ordered, forKey: "read.ids")
        guard first, counted, !uncounted.contains(id) else { return }
        let today = DateText.todayKey
        var days = daily
        days[today, default: 0] += 1
        daily = ReadingMath.pruned(days, today: today)
        total += 1
        if let category, !category.isEmpty { categories[category, default: 0] += 1 }
        defaults.set(daily, forKey: "read.daily")
        defaults.set(total, forKey: "read.total")
        defaults.set(categories, forKey: "read.categories")
    }

    /// 長按卡片「標為未讀」：只動這一篇，不動同事件分組裡的其他報導；足跡不回扣。
    func markUnread(_ id: String) {
        guard ids.remove(id) != nil else { return }
        ordered.removeAll { $0 == id }
        uncounted.insert(id)
        defaults.set(ordered, forKey: "read.ids")
    }

    #if DEBUG
    /// 截圖驗收用：直接換掉足跡資料（不寫進 UserDefaults）。
    func debugReplace(daily: [String: Int], total: Int, categories: [String: Int]) {
        self.daily = daily
        self.total = total
        self.categories = categories
    }
    #endif

    /// 連續閱讀天數。
    var streak: Int { ReadingMath.streak(daily: daily, today: DateText.todayKey) }

    /// 最近 7 天讀的篇數合計。
    var weekCount: Int { ReadingMath.lastDays(7, daily: daily, today: DateText.todayKey).reduce(0) { $0 + $1.count } }
}
