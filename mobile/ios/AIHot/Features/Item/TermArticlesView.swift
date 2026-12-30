import SwiftUI

/// 站上提到一個名詞的文章（小卡的「站上 N 篇」），新的在前面。
struct TermArticlesView: View {
    @Environment(\.palette) private var palette
    @Environment(ReadingQueue.self) private var queue
    let id: Int
    let name: String
    @State private var state: LoadState<Void> = .idle
    @State private var items: [FeedItem] = []
    @State private var total = 0
    @State private var page = 1
    @State private var pageCount = 1
    @State private var loadingMore = false
    @State private var moreFailed = false

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                FeedSkeleton(count: 4, timeline: false)
                    .padding(.horizontal, 16).padding(.top, 12)
                    .frame(maxHeight: .infinity, alignment: .top)
            case let .failed(error):
                ErrorStateView(error: error) { await load() }
            case .loaded:
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        Text("標題或導讀提到它的文章，共 \(total) 篇")
                            .font(AppFont.ui(13.5)).foregroundStyle(palette.text4)
                        ForEach(items) { item in
                            FeedCardLink(item: item, showTags: true, showDate: true)
                                .onAppear { if item.id == items.last?.id { Task { await loadMore() } } }
                        }
                        FeedEnd(loading: loadingMore, error: moreFailed, hasMore: page < pageCount, manual: false, empty: items.isEmpty) { await loadMore() }
                    }
                    .padding(.horizontal, 16).padding(.top, 4)
                }
            }
        }
        .themedBackground()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.large)
        .onAppear { queue.set(items) }
        .onChange(of: items.map(\.id)) { _, _ in queue.set(items) }
        .task { await load() }
    }

    private func load() async {
        guard state.value == nil else { return }
        state = .loading
        do {
            let found = try await APIClient.shared.termArticles(id: id)
            items = found.items; total = found.total; page = found.page; pageCount = found.pageCount
            state = .loaded(())
        } catch { state = .failed(error) }
    }

    private func loadMore() async {
        guard page < pageCount, !loadingMore else { return }
        loadingMore = true; moreFailed = false
        defer { loadingMore = false }
        do {
            let found = try await APIClient.shared.termArticles(id: id, page: page + 1)
            let known = Set(items.map(\.id))
            items.append(contentsOf: found.items.filter { !known.contains($0.id) })
            page = found.page; pageCount = found.pageCount
        } catch { moreFailed = true }
    }
}
