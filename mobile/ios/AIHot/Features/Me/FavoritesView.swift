import SwiftUI

/// 我的 → 收藏：全部收藏，可搜尋標題與來源、左滑刪除、把清單分享出去。
struct FavoritesView: View {
    @Environment(\.palette) private var palette
    @Environment(FavoritesStore.self) private var favorites
    @State private var query = ""

    private var shown: [FavoritesStore.Entry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return favorites.entries }
        return favorites.entries.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.sourceName.localizedCaseInsensitiveContains(q)
        }
    }

    /// 分享出去的純文字清單：一篇兩行（標題、連結）。
    private var exportText: String {
        favorites.entries
            .map { "\($0.title)\n\(AppConfig.webURL(forItem: $0.id).absoluteString)" }
            .joined(separator: "\n\n")
    }

    var body: some View {
        let shown = shown
        List {
            if favorites.entries.isEmpty {
                EmptyStateView(icon: "bookmark", title: "還沒有收藏", detail: "在卡片或文章頁按書籤，就會收進這裡。")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if shown.isEmpty {
                EmptyStateView(icon: "magnifyingglass", title: "收藏裡找不到「\(query)」")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(shown) { entry in
                        NavigationLink(value: Route.item(id: entry.id)) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.title)
                                    .font(AppFont.ui(15.5, .semibold)).lineSpacing(3)
                                    .foregroundStyle(palette.text).lineLimit(2)
                                if let summary = entry.summary, !summary.isEmpty {
                                    Text(summary).font(AppFont.ui(13)).lineSpacing(3).foregroundStyle(palette.text3).lineLimit(2)
                                }
                                Text(entry.sourceName).font(AppFont.ui(12)).foregroundStyle(palette.text4).lineLimit(1)
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(palette.surface)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                withAnimation { favorites.remove(id: entry.id) }
                            } label: {
                                Label("移除", systemImage: "bookmark.slash")
                            }
                        }
                    }
                } footer: {
                    Text("收藏只存在這台裝置，移除 App 會一起消失。")
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜尋收藏")
        .themedBackground()
        .navigationTitle("收藏（\(favorites.entries.count)）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !favorites.entries.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: exportText) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("分享收藏清單")
                }
            }
        }
    }
}
