import SwiftUI

@Observable
final class PoolViewModel {
    var items: [FeedItem] = []
    var page = 1
    var pageCount = 1
    var total = 0
    var todayCount = 0
    var freshness = ""
    var state: LoadState<Void> = .idle
    var isLoadingMore = false
    var loadError = false
    var query = ""
    var tab = "time"         // time | relevance（relevance 需有搜尋詞）
    var filter: FeedFilter = .all
    var suggestions: SearchSuggestions?
    /// 最近搜過的字（新到舊，最多 8 個，存在本機）。
    private(set) var recent: [String] = UserDefaults.standard.stringArray(forKey: "search.recent") ?? []

    private let api = APIClient.shared
    private var generation = 0

    private var q: String? {
        let t = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    @MainActor
    func reload() async {
        generation += 1
        let issued = generation
        if items.isEmpty { state = .loading }; loadError = false
        do {
            let res = try await api.pool(q: q, tab: q == nil ? "time" : tab, page: 1, channel: filter.channel, category: filter.category)
            guard issued == generation else { return }
            items = res.items; page = res.page; pageCount = res.pageCount; total = res.total; todayCount = res.todayCount; freshness = res.freshness
            state = .loaded(())
        } catch {
            guard issued == generation else { return }
            if items.isEmpty { state = .failed(error) } else { state = .loaded(()) }
        }
    }

    @MainActor
    func loadMore() async {
        guard page < pageCount, !isLoadingMore else { return }
        isLoadingMore = true; loadError = false
        let issued = generation
        defer { isLoadingMore = false }
        do {
            let res = try await api.pool(q: q, tab: q == nil ? "time" : tab, page: page + 1, channel: filter.channel, category: filter.category)
            guard issued == generation else { return }
            let known = Set(items.map(\.id))
            items.append(contentsOf: res.items.filter { !known.contains($0.id) })
            page = res.page; pageCount = res.pageCount
        } catch {
            if issued == generation { loadError = true }
        }
    }

    @MainActor
    func loadSuggestions() async {
        guard suggestions == nil else { return }
        suggestions = try? await api.searchSuggestions()
    }

    /// 記下目前的搜尋字（按了鍵盤的搜尋，或點開了搜尋結果）。
    func rememberQuery() {
        guard let q, q.count >= 2 else { return }
        recent = Array(([q] + recent.filter { $0.caseInsensitiveCompare(q) != .orderedSame }).prefix(8))
        UserDefaults.standard.set(recent, forKey: "search.recent")
    }

    func clearRecent() {
        recent = []
        UserDefaults.standard.removeObject(forKey: "search.recent")
    }
}

struct PoolView: View {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style
    @Environment(ReadStore.self) private var readStore
    @Environment(ReadingQueue.self) private var queue
    @Environment(TabSignals.self) private var signals
    @State private var model = PoolViewModel()
    @State private var searchTask: Task<Void, Never>?

    private var searching: Bool { !model.query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var visibleItems: [FeedItem] {
        readStore.unreadOnly ? model.items.filter { !readStore.ids.contains($0.id) } : model.items
    }

    var body: some View {
        let items = visibleItems
        let days = byDay(items) { $0.timelineAt }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    SearchField(text: $model.query, focusTrigger: signals.searchFocus, onSubmit: { model.rememberQuery() })
                        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
                        .id("pool-top")
                    if !searching, !model.recent.isEmpty {
                        RecentSearches(queries: model.recent, pick: { model.query = $0 }, clear: { withAnimation { model.clearRecent() } })
                            .padding(.bottom, 10)
                    }
                    CategoryTabs(selected: $model.filter)
                        .padding(.top, 4).padding(.bottom, 12)
                        .onChange(of: model.filter) { _, _ in Task { await model.reload() } }

                    if searching {
                        HStack(alignment: .center) {
                            PillTabs(items: [("time", "按時間"), ("relevance", "按相關度")], selected: $model.tab, size: 30)
                                .onChange(of: model.tab) { _, _ in Task { await model.reload() } }
                            Spacer()
                            if model.state.value != nil {
                                Text("找到 \(model.total >= 2000 ? "2000+" : "\(model.total)") 條")
                                    .font(AppFont.ui(12)).foregroundStyle(palette.text4)
                            }
                        }
                        .padding(.horizontal, 16).padding(.bottom, 12)
                    }

                    if case let .failed(error) = model.state {
                        ErrorStateView(error: error) { await model.reload() }
                    } else if model.items.isEmpty, model.state.value == nil {
                        FeedSkeleton().padding(.horizontal, 16).padding(.top, 8)
                    } else if days.isEmpty {
                        HStack { Spacer(); unreadToggle }.padding(.horizontal, 16).padding(.bottom, 12)
                        if readStore.unreadOnly, !model.items.isEmpty {
                            EmptyStateView(icon: "checkmark.circle", title: "這一頁都讀過了", detail: "關掉「只看未讀」，或往下載入更多。")
                        } else {
                            EmptyStateView(icon: "magnifyingglass", title: searching ? "找不到「\(model.query)」" : "目前沒有動態",
                                           detail: searching ? "試試其他關鍵字，或從下面的主題進入。" : nil)
                            if searching, let s = model.suggestions { SuggestionsView(suggestions: s).padding(.horizontal, 16) }
                        }
                    } else {
                        ForEach(Array(days.enumerated()), id: \.element.day) { dayIndex, group in
                            Section {
                                ForEach(Array(group.entries.enumerated()), id: \.element.id) { i, item in
                                    TimelineSlot(at: item.timelineAt, isFirst: i == 0, isLast: i == group.entries.count - 1,
                                                 tint: Category.tint(for: item.category, palette, monochrome: style.monochrome)) {
                                        FeedCardLink(item: item, showTags: true)
                                            // 點開搜尋結果，代表這個搜尋字有用：記進最近搜尋。
                                            .simultaneousGesture(TapGesture().onEnded { model.rememberQuery() })
                                    }
                                    .padding(.horizontal, 16)
                                    .onAppear { if item.id == model.items.last?.id { Task { await model.loadMore() } } }
                                }
                                Color.clear.frame(height: 8)
                            } header: {
                                DayHeader(day: group.day, count: group.day == DateText.todayKey && !searching ? model.todayCount : nil,
                                          onMarkRead: { markRead(group.entries) }) {
                                    if dayIndex == 0 { unreadToggle }
                                }
                                .padding(.bottom, 12)
                            }
                        }
                    }

                    FeedEnd(loading: model.isLoadingMore, error: model.loadError, hasMore: model.page < model.pageCount,
                            manual: false, empty: days.isEmpty) { await model.loadMore() }
                }
                .padding(.bottom, 24)
            }
            .pullToRefresh { await model.reload() }
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: signals.count(.all)) { _, _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("pool-top", anchor: .top) }
            }
        }
        .themedBackground()
        .rootChrome("全部動態", subtitle: model.todayCount > 0 ? "今天 \(model.todayCount) 條" : nil)
        .onAppear { queue.set(items) }
        .onChange(of: items.map(\.id)) { _, _ in queue.set(visibleItems) }
        .onChange(of: model.query) { _, _ in
            searchTask?.cancel()
            searchTask = Task {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await model.reload()
            }
        }
        .task {
            if model.items.isEmpty { await model.reload() }
            await model.loadSuggestions()
        }
    }

    private var unreadToggle: some View {
        ToggleChip(title: "只看未讀", on: Binding(get: { readStore.unreadOnly }, set: { readStore.unreadOnly = $0 }))
    }

    /// 日期列的「這一天全部標為已讀」（只標已經載入的）。不算進閱讀足跡。
    private func markRead(_ items: [FeedItem]) {
        withAnimation(.easeInOut(duration: 0.2)) {
            items.forEach { readStore.markRead($0.id, counted: false) }
        }
    }
}

/// 搜尋框下方的最近搜尋：點一個就再搜一次。
private struct RecentSearches: View {
    @Environment(\.palette) private var palette
    let queries: [String]
    let pick: (String) -> Void
    let clear: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 13, weight: .medium)).foregroundStyle(palette.text4)
                ForEach(queries, id: \.self) { q in
                    Button { pick(q) } label: {
                        Text(q).font(AppFont.ui(13)).foregroundStyle(palette.text2).lineLimit(1)
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(palette.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Button(action: clear) {
                    Text("清除").font(AppFont.ui(12.5)).foregroundStyle(palette.text4).frame(height: 30).padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除最近搜尋")
            }
            .padding(.horizontal, 16)
        }
    }
}

struct SuggestionsView: View {
    @Environment(\.palette) private var palette
    let suggestions: SearchSuggestions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "熱門主題")
            FlowLayout(spacing: 8) {
                ForEach(suggestions.topics.prefix(16)) { t in
                    NavigationLink(value: Route.topic(slug: t.slug)) { Badge(text: t.name, tone: .accent) }.buttonStyle(.pressable)
                }
            }
        }
        .padding(.top, 8)
    }
}
