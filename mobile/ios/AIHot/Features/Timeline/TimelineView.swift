import SwiftUI
import WidgetKit

/// 精選與全部共用的「一個篩選」：無、一手（channel=firstParty）或一個分類（網頁版 Filters.tsx）。
enum FeedFilter: Hashable {
    case all
    case firstParty
    case category(String)

    var channel: String { self == .firstParty ? "firstParty" : "all" }
    var category: String? { if case let .category(c) = self { c } else { nil } }

    static let items: [(key: FeedFilter, label: String)] =
        [(.all, "全部"), (.firstParty, "一手")] + Category.allCases.map { (.category($0.rawValue), $0.label) }
}

/// 橫向捲動的分類藥丸列（網頁版 CategoryTabs）。
struct CategoryTabs: View {
    @Environment(\.palette) private var palette
    @Binding var selected: FeedFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            PillTabs(items: FeedFilter.items, selected: $selected, size: 36)
                .padding(.horizontal, 16)
        }
    }
}

@Observable
final class TimelineViewModel {
    var cards: [TimelineCard] = []
    var hot: [HotStripEntry] = []
    var dayCounts: [String: Int] = [:]
    var nextCursor: String?
    var collapsed: Set<String> = []
    var batches = 0
    var state: LoadState<Void> = .idle
    var isLoadingMore = false
    var loadError = false
    var filter: FeedFilter = .all

    static let autoBatches = 3
    private let api = APIClient.shared
    private var generation = 0
    private var topKey: String?

    @MainActor
    func reload() async {
        generation += 1
        let issued = generation
        // 已有內容時不切到載入狀態：重整中畫面不跳動，下拉指示器也能正常收回。
        if cards.isEmpty { state = .loading }
        loadError = false
        do {
            let page = try await api.timeline(channel: filter.channel, category: filter.category)
            guard issued == generation else { return }
            // 精選最上面換了一則時，桌面小工具跟著更新（切換分類不算）。
            if filter == .all, let top = page.cards.first?.key, top != topKey {
                topKey = top
                WidgetCenter.shared.reloadAllTimelines()
            }
            cards = page.cards; hot = page.hot ?? []; dayCounts = page.dayCounts; nextCursor = page.nextCursor
            batches = 1; collapsed = []
            state = .loaded(())
        } catch {
            guard issued == generation else { return }
            if cards.isEmpty { state = .failed(error) } else { state = .loaded(()) }
        }
    }

    @MainActor
    func loadMore() async {
        guard let cursor = nextCursor, !isLoadingMore else { return }
        isLoadingMore = true; loadError = false
        let issued = generation
        defer { isLoadingMore = false }
        do {
            let page = try await api.timeline(channel: filter.channel, category: filter.category, cursor: cursor)
            guard issued == generation else { return }
            let known = Set(cards.map(\.key))
            cards.append(contentsOf: page.cards.filter { !known.contains($0.key) })
            dayCounts.merge(page.dayCounts) { _, new in new }
            nextCursor = page.nextCursor
            batches += 1
        } catch {
            if issued == generation { loadError = true }
        }
    }

    func toggle(day: String) {
        if collapsed.contains(day) { collapsed.remove(day) } else { collapsed.insert(day) }
    }
}

struct TimelineView: View {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style
    @Environment(ReadStore.self) private var readStore
    @Environment(ReadingQueue.self) private var queue
    @Environment(SpeechPlayer.self) private var speech
    @Environment(TabSignals.self) private var signals
    @State private var model = TimelineViewModel()
    /// 速覽開啟當下的卡片快照。
    @State private var deckCards: [TimelineCard] = []
    @State private var showDeck = false

    private static let speechSource = "featured"
    private var unreadOnly: Bool { readStore.unreadOnly }
    private var speakingHere: Bool { speech.isActive && speech.source == Self.speechSource }

    private var visibleCards: [TimelineCard] {
        unreadOnly ? model.cards.filter(readStore.isUnread) : model.cards
    }

    private var subtitle: String {
        let today = DateText.todayKey
        return "\(DateText.monthDay(today)) \(DateText.weekdayShort(today))"
    }

    var body: some View {
        let visible = visibleCards
        let days = byDay(visible) { $0.anchorAt }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    CategoryTabs(selected: $model.filter)
                        .padding(.top, 4).padding(.bottom, 12)
                        .id("feed-top")
                        .onChange(of: model.filter) { _, _ in Task { await model.reload() } }

                    if !model.hot.isEmpty {
                        HotTopicsPanel(entries: model.hot).padding(.horizontal, 16).padding(.bottom, 16)
                    }

                    if case let .failed(error) = model.state {
                        ErrorStateView(error: error) { await model.reload() }
                    } else if model.cards.isEmpty, model.state.value == nil {
                        FeedSkeleton().padding(.horizontal, 16).padding(.top, 8)
                    } else if days.isEmpty {
                        HStack { Spacer(); unreadToggle }.padding(.horizontal, 16).padding(.bottom, 12)
                        if unreadOnly {
                            EmptyStateView(icon: "checkmark.circle", title: model.nextCursor != nil ? "這批精選都讀過了" : "沒有未讀的精選內容",
                                           detail: model.nextCursor != nil ? "點下方按鈕，繼續找更早的未讀精選。" : "關掉「只看未讀」可以看到全部內容。")
                        } else {
                            EmptyStateView(icon: "tray", title: "這個篩選下還沒有精選內容", detail: "換個類別看看，或者去全部動態裡找找。")
                        }
                    } else {
                        ForEach(Array(days.enumerated()), id: \.element.day) { dayIndex, group in
                            let collapsed = model.collapsed.contains(group.day)
                            let count = unreadOnly ? group.entries.count : (model.dayCounts[group.day] ?? group.entries.count)
                            Section {
                                if !collapsed {
                                    ForEach(Array(group.entries.enumerated()), id: \.element.key) { i, card in
                                        TimelineSlot(at: card.anchorAt, isFirst: i == 0, isLast: i == group.entries.count - 1,
                                                     tint: Category.tint(for: card.item.category, palette, monochrome: style.monochrome)) {
                                            FeedCardLink(item: card.item, group: card.group, showReason: true, forceUnread: unreadOnly)
                                        }
                                        .padding(.horizontal, 16)
                                        .onAppear {
                                            if card.key == model.cards.last?.key, model.batches < TimelineViewModel.autoBatches { Task { await model.loadMore() } }
                                        }
                                    }
                                    Color.clear.frame(height: 8)
                                }
                            } header: {
                                DayHeader(day: group.day, count: count, collapsed: collapsed,
                                          onToggle: { withAnimation(.easeInOut(duration: 0.2)) { model.toggle(day: group.day) } },
                                          onMarkRead: { markRead(group.entries) }) {
                                    if dayIndex == 0 { unreadToggle }
                                }
                                .padding(.bottom, collapsed ? 0 : 12)
                            }
                        }
                    }

                    FeedEnd(loading: model.isLoadingMore, error: model.loadError, hasMore: model.nextCursor != nil,
                            manual: model.batches >= TimelineViewModel.autoBatches, empty: days.isEmpty) { await model.loadMore() }
                }
                .padding(.bottom, 24)
            }
            .pullToRefresh { await model.reload() }
            .onChange(of: signals.count(.featured)) { _, _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("feed-top", anchor: .top) }
            }
        }
        .themedBackground()
        .rootChrome("精選", subtitle: subtitle) {
            HStack(spacing: 8) {
                HeaderIconButton(systemName: speakingHere && speech.isPlaying ? "pause.fill" : "headphones",
                                 label: speakingHere && speech.isPlaying ? "暫停\(AppCopy.listen)" : "\(AppCopy.listen)精選",
                                 active: speakingHere) { toggleSpeech(visible) }
                HeaderIconButton(systemName: "rectangle.stack", label: "精選速覽") { openDeck(visible) }
            }
            .disabled(visible.isEmpty)
            .opacity(visible.isEmpty ? 0.4 : 1)
        }
        .onAppear { queue.set(visible.map(\.item)) }
        .onChange(of: visible.map(\.item.id)) { _, _ in queue.set(visibleCards.map(\.item)) }
        .onChange(of: model.cards, initial: true) { _, cards in
            // 打開分組的代表稿時，同一件事的其他報導一起算已讀；不然有分組的卡片點過還一直留在「只看未讀」。
            cards.forEach(readStore.rememberGroup(of:))
        }
        .onChange(of: signals.linkOpens) { _, _ in showDeck = false }
        .fullScreenCover(isPresented: $showDeck) {
            DeckView(cards: deckCards)
        }
        .task {
            if model.cards.isEmpty { await model.reload() }
            #if DEBUG
            if DebugScreen.requested == .deck, !showDeck { openDeck(model.cards) }
            #endif
        }
        .onChange(of: unreadOnly) { _, on in
            // 開啟篩選後整頁都讀過：自動再翻幾頁，直到有東西可看。
            if on, days.isEmpty, model.nextCursor != nil, model.batches < TimelineViewModel.autoBatches { Task { await model.loadMore() } }
        }
    }

    private var unreadToggle: some View {
        ToggleChip(title: "只看未讀", on: Binding(get: { readStore.unreadOnly }, set: { readStore.unreadOnly = $0 }))
    }

    /// 日期列的「這一天全部標為已讀」。不算進閱讀足跡，只有真的點開文章才算。
    private func markRead(_ cards: [TimelineCard]) {
        withAnimation(.easeInOut(duration: 0.2)) {
            cards.forEach { readStore.markRead($0.item.id, counted: false) }
        }
    }

    /// 唸目前列表上的精選：從還沒讀的第一則開始，都讀過就從頭。已經在播這一份時切換暫停與續播。
    private func toggleSpeech(_ cards: [TimelineCard]) {
        if speakingHere { speech.toggle(); return }
        let items = SpeechQueue.featured(cards.map(\.item))
        let start = items.firstIndex { !readStore.ids.contains($0.id) } ?? 0
        speech.play(items, title: "精選\(AppCopy.listen)", source: Self.speechSource, startAt: start)
    }

    private func openDeck(_ cards: [TimelineCard]) {
        guard !cards.isEmpty else { return }
        deckCards = cards
        showDeck = true
    }
}

/// 列表底部：載入中、重試、「載入更多」（自動翻幾頁後改為手動）或「已經到底了」。
struct FeedEnd: View {
    @Environment(\.palette) private var palette
    let loading: Bool
    let error: Bool
    let hasMore: Bool
    let manual: Bool
    let empty: Bool
    let onMore: () async -> Void

    var body: some View {
        HStack {
            Spacer()
            if loading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("正在載入") }
                    .font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
            } else if error {
                Button { Task { await onMore() } } label: {
                    Text("載入失敗，點此重試").font(AppFont.ui(13)).foregroundStyle(palette.hot)
                        .padding(.horizontal, 16).frame(height: 36)
                        .overlay(Capsule().strokeBorder(palette.hot.opacity(0.3), lineWidth: 1))
                }.buttonStyle(.plain)
            } else if hasMore {
                if manual {
                    Button { Task { await onMore() } } label: {
                        Text("載入更多").font(AppFont.ui(13, .medium)).foregroundStyle(palette.text2)
                            .padding(.horizontal, 20).frame(height: 36)
                            .background(palette.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            } else if !empty {
                Text("已經到底了").font(AppFont.ui(12)).foregroundStyle(palette.text4)
            }
            Spacer()
        }
        .padding(.vertical, 24)
    }
}

/// 首頁頂端的熱點榜：紅點、彩色名次、標題、臉譜、熱度與升降（網頁版 HotTopics）。
struct HotTopicsPanel: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entries: [HotStripEntry]
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().fill(palette.hot.opacity(0.35)).frame(width: 8, height: 8).scaleEffect(pulse ? 2.2 : 1).opacity(pulse ? 0 : 0.6)
                        Circle().fill(palette.hot).frame(width: 8, height: 8)
                    }
                    Text("當前熱點").font(AppFont.ui(14, .semibold)).foregroundStyle(palette.text)
                }
                Spacer()
                NavigationLink(value: Route.hot) {
                    HStack(spacing: 3) { Text("完整榜單"); Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)) }
                        .font(AppFont.ui(12.5)).foregroundStyle(palette.text3)
                }
            }
            .padding(.bottom, 6)
            ForEach(Array(entries.prefix(4).enumerated()), id: \.element.id) { i, e in
                Group {
                    if let s = e.storyPublicId { NavigationLink(value: Route.story(publicId: s)) { row(i, e) } }
                    else if let id = e.itemId { NavigationLink(value: Route.item(id: id)) { row(i, e) } }
                    else { row(i, e) }
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
        .background {
            RadialGradient(colors: [palette.hotSoft, palette.hot.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: 320)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .cardSurface()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }

    private func row(_ i: Int, _ e: HotStripEntry) -> some View {
        let heat = Int(e.heat.rounded())
        return HStack(spacing: 10) {
            Text("\(e.rank)")
                .font(.system(size: 15, weight: .black)).monospacedDigit()
                .foregroundStyle(HotRank.color(i, palette))
                .frame(width: 18)
            // 手機上一行就這麼寬，位置盡量讓給標題：來源最多露兩個，全部的在「完整榜單」。
            Text(e.title).font(AppFont.ui(14.5, .semibold)).foregroundStyle(palette.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Faces(participants: Array(e.participants.prefix(2)), total: 2)
            HStack(spacing: 4) {
                Text("\(heat)").font(AppFont.figure(14, .semibold)).foregroundStyle(palette.text2)
                trend(e.trend).frame(width: 20)
            }
            .frame(minWidth: 42, alignment: .trailing)
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(e.rank) 名，\(e.title)，熱度 \(heat)")
    }

    @ViewBuilder
    private func trend(_ t: String) -> some View {
        switch t {
        case "up": Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold)).foregroundStyle(palette.hot)
        case "down": Image(systemName: "arrow.down.right").font(.system(size: 11, weight: .bold)).foregroundStyle(palette.text4)
        case "new":
            Text("新").font(AppFont.ui(10.5, .semibold)).foregroundStyle(palette.accent)
                .padding(.horizontal, 4).padding(.vertical, 2)
                .background(palette.accentSoft, in: Capsule())
                .fixedSize()
        case "flat": Image(systemName: "minus").font(.system(size: 11, weight: .bold)).foregroundStyle(palette.text4)
        default: EmptyView()
        }
    }
}

/// 熱點名次的顏色：第一名用警示色，二、三名用琥珀色，其餘是次要文字色；跟著主題走。
enum HotRank {
    static func color(_ index: Int, _ palette: AppTheme.Palette) -> Color {
        switch index {
        case 0: palette.hot
        case 1: palette.amber
        case 2: palette.amber.opacity(0.78)
        default: palette.text4
        }
    }
}

/// 疊放的來源臉譜。
struct Faces: View {
    @Environment(\.palette) private var palette
    let participants: [HotParticipant]
    let total: Int

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(participants.prefix(3).enumerated()), id: \.offset) { _, p in
                SourceAvatar(name: p.name, iconUrl: p.iconUrl, size: 20)
                    .overlay(Circle().strokeBorder(palette.surface, lineWidth: 1.5))
            }
            if total > 3 {
                Text("+\(total - 3)").font(AppFont.ui(10, .semibold)).foregroundStyle(palette.text4)
                    .frame(width: 20, height: 20).background(palette.sunk, in: Circle())
                    .overlay(Circle().strokeBorder(palette.surface, lineWidth: 1.5))
            }
        }
    }
}
