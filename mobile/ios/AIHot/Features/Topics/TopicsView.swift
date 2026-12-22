import SwiftUI

/// 「主題」分頁：依分組列出所有主題，可用上方的搜尋框篩選名稱與說明。
struct TopicsView: View {
    @Environment(\.palette) private var palette
    @Environment(TabSignals.self) private var signals
    @State private var state: LoadState<TopicsResponse> = .idle
    @State private var query = ""

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    SearchField(text: $query, prompt: "找主題：公司、模型、技術…")
                        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 16)
                        .id("topics-top")
                    switch state {
                    case .idle, .loading:
                        FeedSkeleton(count: 5, timeline: false).padding(.horizontal, 16)
                    case let .failed(error):
                        ErrorStateView(error: error) { await load() }
                    case let .loaded(res):
                        groups(res)
                    }
                }
                .padding(.bottom, 24)
            }
            .pullToRefresh { await load() }
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: signals.count(.topics)) { _, _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("topics-top", anchor: .top) }
            }
        }
        .themedBackground()
        .rootChrome("主題")
        .task { if state.value == nil { await load() } }
    }

    @ViewBuilder
    private func groups(_ res: TopicsResponse) -> some View {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = q.isEmpty ? res.topics : res.topics.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.definition.localizedCaseInsensitiveContains(q)
        }
        if matched.isEmpty {
            EmptyStateView(icon: "magnifyingglass", title: "找不到「\(q)」", detail: "換個說法試試，例如公司或模型的名字。")
        } else {
            ForEach(res.groups) { group in
                let topics = matched.filter { $0.group == group.key }
                if !topics.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Kicker(text: group.name)
                            Text(group.blurb).font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                        }
                        VStack(spacing: 0) {
                            ForEach(topics) { topic in
                                NavigationLink(value: Route.topic(slug: topic.slug)) {
                                    TopicRow(topic: topic, divider: topic.id != topics.last?.id)
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .cardSurface()
                    }
                    .padding(.horizontal, 16).padding(.bottom, 26)
                }
            }
        }
    }

    private func load() async {
        if state.value == nil { state = .loading }
        do { state = .loaded(try await APIClient.shared.topics()) }
        catch { if state.value == nil { state = .failed(error) } }
    }
}

/// 主題的一列：品牌圖、名稱與近 30 日新增、一句說明、最新一則標題，右側是總篇數。
struct TopicRow: View {
    @Environment(\.palette) private var palette
    let topic: TopicSummary
    var divider = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.accentSoft)
                if let src = topic.brand?.src, let url = APIClient.shared.resolveMedia(src) {
                    AsyncImage(url: url) { image in image.resizable().scaledToFit().padding(6) } placeholder: { monogram }
                } else { monogram }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(topic.name).font(AppFont.ui(16, .semibold)).foregroundStyle(palette.text).lineLimit(1)
                    if topic.recent > 0 {
                        Text("30 日 +\(topic.recent)")
                            .font(AppFont.ui(10.5, .semibold)).monospacedDigit().foregroundStyle(palette.accent)
                            .padding(.horizontal, 6).frame(height: 16)
                            .background(palette.accentSoft, in: Capsule())
                    }
                }
                Text(topic.definition)
                    .font(AppFont.ui(12.5)).lineSpacing(3).foregroundStyle(palette.text3)
                    .lineLimit(2).multilineTextAlignment(.leading)
                if let latest = topic.latest {
                    HStack(spacing: 6) {
                        Circle().fill(palette.accent).frame(width: 4, height: 4)
                        Text(latest.title).lineLimit(1)
                    }
                    .font(AppFont.ui(12)).foregroundStyle(palette.text4)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(topic.total)").font(.system(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(palette.text)
                Text("篇").font(AppFont.ui(10.5)).foregroundStyle(palette.text4)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.leading, 66) }
        }
    }

    private var monogram: some View {
        Text(topic.brand?.monogram ?? String(topic.name.prefix(1))).font(AppFont.ui(17, .bold)).foregroundStyle(palette.accent)
    }
}

struct TopicDetailView: View {
    @Environment(\.palette) private var palette
    @Environment(ReadingQueue.self) private var queue
    let slug: String
    @State private var state: LoadState<TopicPage> = .idle
    @State private var items: [FeedItem] = []
    @State private var page = 1
    @State private var pageCount = 1
    @State private var loadingMore = false

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                FeedSkeleton(count: 4, timeline: false)
                    .padding(.horizontal, 16).padding(.top, 12)
                    .frame(maxHeight: .infinity, alignment: .top)
            case let .failed(error): ErrorStateView(error: error) { await load() }
            case let .loaded(pageData):
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Kicker(text: pageData.topic.groupName)
                            Text(pageData.topic.definition)
                                .font(AppFont.ui(14.5)).lineSpacing(5).foregroundStyle(palette.text3)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 6) {
                                Badge(text: "精選 \(pageData.topic.total) 篇", tone: .selected)
                                Badge(text: "全部 \(pageData.topic.poolTotal) 篇")
                                if pageData.topic.recent > 0 { Badge(text: "30 日 +\(pageData.topic.recent)", tone: .accent) }
                            }
                        }
                        .padding(.bottom, 4)
                        if items.isEmpty {
                            EmptyStateView(icon: "tray", title: "這個主題還沒有文章")
                        }
                        ForEach(items) { item in
                            FeedCardLink(item: item, showTags: true, showDate: true)
                                .onAppear { if item.id == items.last?.id { Task { await loadMore() } } }
                        }
                        if loadingMore { ProgressView().frame(maxWidth: .infinity).padding() }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                }
                .navigationTitle(pageData.topic.name)
            }
        }
        .themedBackground()
        .navigationBarTitleDisplayMode(.large)
        .onAppear { queue.set(items) }
        .onChange(of: items.map(\.id)) { _, _ in queue.set(items) }
        .task(id: slug) { await load() }
    }

    private func load() async {
        guard state.value == nil else { return }
        state = .loading
        do {
            let res = try await APIClient.shared.topic(slug: slug, page: 1)
            items = res.items; page = res.page; pageCount = res.pageCount
            state = .loaded(res)
        } catch { state = .failed(error) }
    }

    private func loadMore() async {
        guard page < pageCount, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        if let res = try? await APIClient.shared.topic(slug: slug, page: page + 1) {
            let known = Set(items.map(\.id))
            items.append(contentsOf: res.items.filter { !known.contains($0.id) })
            page = res.page; pageCount = res.pageCount
        }
    }
}
