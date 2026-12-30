import SwiftUI

/// 所有 NavigationStack 共用的路由。
enum Route: Hashable {
    case item(id: String)
    case story(publicId: String)
    case daily(key: String)
    case report(kind: String, key: String)
    case dailyArchive
    case topic(slug: String)
    case group(factId: String, title: String)
    case term(id: Int, name: String)
    case themes
    case appIcon
    case notifications
    case hot
    case favorites
    case widgets
}

struct AppDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { route in
            destination(route)
                // 分頁根頁面隱藏了系統導覽列（RootChrome）；推進去的頁面明確要回來，返回鈕才不會消失。
                .toolbar(.visible, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case let .item(id): ItemDetailView(itemID: id)
        case let .story(publicId): StoryDetailView(publicId: publicId)
        case let .daily(key): DailyReportView(key: key)
        case let .report(kind, key): DailyReportView(key: key, kind: ReportKind(rawValue: kind) ?? .daily)
        case .dailyArchive: DailyArchiveView()
        case let .topic(slug): TopicDetailView(slug: slug)
        case let .group(factId, title): GroupReportsView(factId: factId, title: title)
        case let .term(id, name): TermArticlesView(id: id, name: name)
        case .themes: ThemePickerView()
        case .appIcon: AppIconPickerView()
        case .notifications: NotificationSettingsView()
        case .hot: HotRankingView()
        case .favorites: FavoritesView()
        case .widgets: WidgetGuideView()
        }
    }
}

extension View {
    func appDestinations() -> some View { modifier(AppDestinations()) }
}

enum Tab: String, CaseIterable {
    case featured, all, daily, topics, me
}

/// 分頁之間的小訊號：再點一次目前的分頁要捲回頂端；主畫面捷徑「搜尋」要把游標放進搜尋框；
/// 從通知或捷徑打開一頁時，蓋在上面的速覽和播放清單要先收起來，不然新頁面開在底下看不到。
@Observable
final class TabSignals {
    private(set) var tops: [Tab: Int] = [:]
    private(set) var searchFocus = 0
    private(set) var linkOpens = 0

    func count(_ tab: Tab) -> Int { tops[tab] ?? 0 }
    func scrollToTop(_ tab: Tab) { tops[tab, default: 0] += 1 }
    func focusSearch() { searchFocus += 1 }
    func linkOpened() { linkOpens += 1 }
}

struct RootTabView: View {
    @Environment(\.palette) private var palette
    @Environment(DeepLinkRouter.self) private var router
    @Environment(PushManager.self) private var push

    @State private var tab: Tab = .featured
    @State private var featuredPath = NavigationPath()
    @State private var allPath = NavigationPath()
    @State private var dailyPath = NavigationPath()
    @State private var topicsPath = NavigationPath()
    @State private var mePath = NavigationPath()
    @State private var signals = TabSignals()
    @State private var askedForPush = UserDefaults.standard.bool(forKey: "push.asked")
    @State private var launchedByLink = false
    @State private var showWhatsNew = false
    #if DEBUG
    @Environment(ReadStore.self) private var debugReadStore
    @Environment(FavoritesStore.self) private var debugFavorites
    @Environment(SpeechPlayer.self) private var debugSpeech
    @State private var debugSheet: DebugScreen?
    #endif

    /// 再點一次目前的分頁：不在根頁就退回根頁，已經在根頁就捲回頂端。
    private var selection: Binding<Tab> {
        Binding(get: { tab }, set: { new in
            if new == tab { reselect(new) }
            tab = new
        })
    }

    var body: some View {
        TabView(selection: selection) {
            NavigationStack(path: $featuredPath) { TimelineView().appDestinations() }
                .miniPlayer()
                .tabItem { Label("精選", systemImage: "sparkles") }.tag(Tab.featured)
            NavigationStack(path: $allPath) { PoolView().appDestinations() }
                .miniPlayer()
                .tabItem { Label("全部", systemImage: "list.bullet.rectangle") }.tag(Tab.all)
            NavigationStack(path: $dailyPath) { DailyHomeView().appDestinations() }
                .miniPlayer()
                .tabItem { Label("日報", systemImage: "newspaper") }.tag(Tab.daily)
            NavigationStack(path: $topicsPath) { TopicsView().appDestinations() }
                .miniPlayer()
                .tabItem { Label("主題", systemImage: "square.grid.2x2") }.tag(Tab.topics)
            NavigationStack(path: $mePath) { MeView().appDestinations() }
                .miniPlayer()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }.tag(Tab.me)
        }
        .environment(signals)
        .toolbarBackground(palette.surface, for: .tabBar)
        .minimizingTabBar()
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: router.pending) { _, link in
            guard let link else { return }
            open(link)
            router.pending = nil
        }
        .onAppear {
            if let link = router.pending {
                launchedByLink = true
                open(link)
                router.pending = nil
            }
        }
        .sheet(isPresented: $showWhatsNew) { WhatsNewSheet() }
        #if DEBUG
        .sheet(item: $debugSheet) { screen in DebugScreen.sheet(screen) }
        #endif
        .task { await firstLaunchTasks() }
    }

    private func firstLaunchTasks() async {
        #if DEBUG
        if DebugScreen.wantsSeed {
            debugReadStore.debugSeed()
            if debugFavorites.entries.isEmpty, let page = try? await APIClient.shared.timeline() {
                for card in page.cards.prefix(4) { debugFavorites.toggle(item: card.item) }
            }
        }
        if DebugScreen.wantsSpeak {
            debugSpeech.play(DebugScreen.sampleSpeechItems, title: "精選速覽", source: "debug")
        } else if DebugScreen.wantsSpeech {
            debugSpeech.debugLoad(DebugScreen.sampleSpeechItems, title: "精選速覽", at: 1)
        }
        if let screen = DebugScreen.requested {
            await openDebugScreen(screen)
            await DebugScreen.applyScroll()
            return
        }
        if DebugScreen.wantsSeed || DebugScreen.wantsSpeech || DebugScreen.wantsSpeak { return }
        #endif
        if !askedForPush {
            // 第一次開啟就詢問通知；之後交給設定頁。新安裝不必看「這一版的新功能」。
            UserDefaults.standard.set(true, forKey: "push.asked")
            WhatsNew.markSeen()
            askedForPush = true
            try? await Task.sleep(for: .seconds(1.5))
            await push.requestAuthorization()
        } else if !launchedByLink, WhatsNew.isUnseen {
            // 更新後第一次開啟：介紹一次新功能。從通知或捷徑進來時不打擾，留到下次。
            try? await Task.sleep(for: .seconds(0.8))
            showWhatsNew = true
        }
    }

    private func reselect(_ t: Tab) {
        switch t {
        case .featured: if featuredPath.isEmpty { signals.scrollToTop(t) } else { featuredPath = NavigationPath() }
        case .all: if allPath.isEmpty { signals.scrollToTop(t) } else { allPath = NavigationPath() }
        case .daily: if dailyPath.isEmpty { signals.scrollToTop(t) } else { dailyPath = NavigationPath() }
        case .topics: if topicsPath.isEmpty { signals.scrollToTop(t) } else { topicsPath = NavigationPath() }
        case .me: if mePath.isEmpty { signals.scrollToTop(t) } else { mePath = NavigationPath() }
        }
    }

    private func open(_ link: DeepLink) {
        showWhatsNew = false
        signals.linkOpened()
        switch link {
        case let .item(id):
            tab = .featured; featuredPath.append(Route.item(id: id))
        case let .story(publicId):
            tab = .featured; featuredPath.append(Route.story(publicId: publicId))
        case let .daily(key):
            tab = .daily; dailyPath.append(Route.daily(key: key))
        case .latestDaily:
            tab = .daily; dailyPath = NavigationPath()
        case .hot:
            tab = .featured; featuredPath = NavigationPath(); featuredPath.append(Route.hot)
        case .search:
            tab = .all; allPath = NavigationPath(); signals.focusSearch()
        case .favorites:
            tab = .me; mePath = NavigationPath(); mePath.append(Route.favorites)
        }
    }

    #if DEBUG
    /// 只在 Debug 建置：依啟動參數直接開到指定畫面（見 DebugScreens.swift）。
    private func openDebugScreen(_ screen: DebugScreen) async {
        var id = UserDefaults.standard.string(forKey: "debug.id") ?? ""
        if id.isEmpty {
            // 沒指定 id：取目前站上的第一筆，畫面才有真的內容。
            switch screen {
            case .item: id = (try? await APIClient.shared.timeline())?.cards.first?.item.id ?? ""
            case .story: id = (try? await APIClient.shared.hot())?.entries.first?.story.publicId ?? ""
            case .topic: id = (try? await APIClient.shared.topics())?.topics.first?.slug ?? ""
            default: break
            }
        }
        switch screen {
        case .featured, .deck: tab = .featured
        case .all: tab = .all
        case .search: tab = .all; signals.focusSearch()
        case .daily: tab = .daily
        case .topics: tab = .topics
        case .me: tab = .me
        case .themes: tab = .me; mePath.append(Route.themes)
        case .favorites: tab = .me; mePath.append(Route.favorites)
        case .notifications: tab = .me; mePath.append(Route.notifications)
        case .widgets: tab = .me; mePath.append(Route.widgets)
        case .hot: tab = .featured; featuredPath.append(Route.hot)
        case .item: tab = .featured; featuredPath.append(Route.item(id: id))
        case .story: tab = .featured; featuredPath.append(Route.story(publicId: id))
        case .topic: tab = .topics; topicsPath.append(Route.topic(slug: id))
        case .term: tab = .featured; featuredPath.append(Route.term(id: Int(id) ?? 0, name: "名詞"))
        case .whatsNew: showWhatsNew = true
        case .nowPlaying, .shareItem, .shareReport, .reading: debugSheet = screen
        }
    }
    #endif
}

private extension View {
    /// iOS 26 起往下捲時分頁列縮成一小顆，多一點閱讀空間；舊系統照原樣。
    @ViewBuilder func minimizingTabBar() -> some View {
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}
