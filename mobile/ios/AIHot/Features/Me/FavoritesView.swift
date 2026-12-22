import SwiftUI

/// 我的 → 收藏：全部收藏，新的在上；可搜尋標題與來源、把清單分享出去。只存在這支 iPhone。
struct FavoritesView: View {
    @Environment(\.palette) private var palette
    @Environment(FavoritesStore.self) private var favorites
    @Environment(ReadingQueue.self) private var queue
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
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if favorites.entries.isEmpty {
                    EmptyStateView(icon: "bookmark", title: "還沒有收藏", detail: "在卡片或文章頁按書籤，就會收進這裡；只存在這支 iPhone。")
                        .padding(.top, 60)
                } else if shown.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "收藏裡找不到「\(query)」").padding(.top, 40)
                } else {
                    ForEach(shown) { entry in
                        NavigationLink(value: Route.item(id: entry.id)) {
                            FavoriteCard(entry: entry) { remove(entry) }
                        }
                        .buttonStyle(.pressable)
                        .contextMenu {
                            Button(role: .destructive) { remove(entry) } label: { Label("取消收藏", systemImage: "bookmark.slash") }
                            ShareLink(item: AppConfig.webURL(forItem: entry.id)) { Label("分享連結", systemImage: "square.and.arrow.up") }
                        }
                    }
                    Text("收藏只存在這支 iPhone，移除 App 會一起消失。")
                        .font(AppFont.ui(12)).foregroundStyle(palette.text4)
                        .frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜尋收藏")
        .scrollDismissesKeyboard(.immediately)
        .themedBackground()
        .navigationTitle(favorites.entries.isEmpty ? "收藏" : "收藏（\(favorites.entries.count)）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !favorites.entries.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: exportText) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("分享收藏清單")
                }
            }
        }
        .onAppear { updateQueue() }
        .onChange(of: shown.map(\.id)) { _, _ in updateQueue() }
    }

    private func remove(_ entry: FavoritesStore.Entry) {
        withAnimation(.easeInOut(duration: 0.2)) { favorites.remove(id: entry.id) }
    }

    /// 從收藏點進文章，底下的「接著讀」照收藏的順序走。
    private func updateQueue() {
        queue.set(entries: shown.map { ReadingQueue.Entry(id: $0.id, title: $0.title, source: $0.sourceName) })
    }
}

/// 收藏日期的寫法：「12月22日 收藏」。
private func savedText(_ date: Date) -> String {
    "\(DateText.monthDay(DateText.dayKey(date))) 收藏"
}

/// 收藏頁的一張卡片。
private struct FavoriteCard: View {
    @Environment(\.palette) private var palette
    let entry: FavoritesStore.Entry
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if entry.category != nil { CategoryChip(key: entry.category).fixedSize() }
                Text(entry.sourceName).font(AppFont.ui(12.5)).foregroundStyle(palette.text4).lineLimit(1)
                Spacer(minLength: 6)
                Text(savedText(entry.savedAt)).font(AppFont.ui(11.5)).foregroundStyle(palette.text4)
                Button(action: remove) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .frame(width: 34, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -10).padding(.vertical, -8)
                .accessibilityLabel("取消收藏")
            }
            .frame(minHeight: 28)
            Text(entry.title)
                .font(AppFont.ui(16.5, .semibold)).lineSpacing(4)
                .foregroundStyle(palette.text)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if let summary = entry.summary, !summary.isEmpty {
                Text(summary)
                    .font(AppFont.ui(14)).lineSpacing(4)
                    .foregroundStyle(palette.text3)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// 「我的」頁裡收藏的一列：標題兩行、來源與收藏日期。
struct FavoriteLine: View {
    @Environment(\.palette) private var palette
    let entry: FavoritesStore.Entry
    var divider = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bookmark.fill").font(.system(size: 13)).foregroundStyle(palette.accent).padding(.top, 3)
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.title)
                    .font(AppFont.ui(15, .semibold)).lineSpacing(3).foregroundStyle(palette.text)
                    .lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(entry.sourceName).lineLimit(1)
                    Text("·")
                    Text(savedText(entry.savedAt))
                }
                .font(AppFont.ui(12)).foregroundStyle(palette.text4)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text4).padding(.top, 4)
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.leading, 39) }
        }
    }
}
