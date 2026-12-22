import SwiftUI

// 列表卡片（網頁版 FeedItem）。精選、全部、主題頁共用。
// 第一行是分類色點、來源與評分環；標題、摘要之後是同事件的說明與推薦理由。

struct FeedCard: View {
    @Environment(\.palette) private var palette
    @Environment(ReadStore.self) private var readStore
    @Environment(FavoritesStore.self) private var favorites
    let item: FeedItem
    var group: GroupInfo? = nil
    /// 精選頁：顯示推薦理由；全部頁：顯示標籤與「精選」記號。
    var showReason = false
    var showTags = false
    var forceUnread = false
    /// 沒有時間軸的列表（主題頁）在來源後面帶日期。
    var showDate = false

    var body: some View {
        let read = readStore.ids.contains(item.id) && !forceUnread
        VStack(alignment: .leading, spacing: 0) {
            topLine.frame(minHeight: 30)

            Text(item.title)
                .font(AppFont.ui(17, .semibold))
                .lineSpacing(4)
                .foregroundStyle(read ? palette.text4 : palette.text)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            if let summary = item.summary, !summary.isEmpty {
                Text(summary)
                    .font(AppFont.ui(14.5))
                    .lineSpacing(5)
                    .foregroundStyle(palette.text3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }

            if showTags, !item.tags.isEmpty {
                HStack(spacing: 10) {
                    ForEach(item.tags.prefix(3), id: \.self) { Text("#\($0)") }
                }
                .font(AppFont.ui(12)).foregroundStyle(palette.text4)
                .lineLimit(1)
                .padding(.top, 8)
            }

            if let same = item.sameEvent {
                Text("同一件事，精選收錄的是《\(same.title)》")
                    .font(AppFont.ui(12.5)).foregroundStyle(palette.text4).lineLimit(1).padding(.top, 8)
            }

            if let group, group.additionalSourceCount > 0 || group.reportCount > 1 {
                HStack(spacing: 5) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 11, weight: .semibold))
                    Text("另外 \(max(group.additionalSourceCount, group.reportCount - 1)) 家也報導了")
                }
                .font(AppFont.ui(12.5, .medium)).foregroundStyle(palette.accent).padding(.top, 8)
            }

            if showReason, let reason = item.reason, !reason.isEmpty {
                Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.top, 10)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "sparkle").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accent)
                    Text("推薦理由：\(reason)")
                        .font(AppFont.ui(13))
                        .lineSpacing(4)
                        .foregroundStyle(palette.note)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var source: some View {
        Text(showDate ? "\(item.source.name) · \(DateText.relative(item.timelineAt))" : item.source.name)
            .font(AppFont.ui(12.5)).foregroundStyle(palette.text4).lineLimit(1)
    }

    /// 「精選」的小記號，圖示和精選分頁一樣。
    private var selectedMark: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(palette.amber)
            .frame(width: 18, height: 18)
            .background(palette.amberSoft, in: Circle())
            .accessibilityLabel("精選")
    }

    private var topLine: some View {
        let saved = favorites.contains(item.id)
        return HStack(spacing: 8) {
            CategoryChip(key: item.category).fixedSize()
            if item.selected, !showReason {
                // 來源放得下才寫出「精選」兩個字；放不下就只留圖示，把位置讓給來源。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { source; Badge(text: "精選", tone: .selected).fixedSize() }
                    HStack(spacing: 6) { source; selectedMark }
                }
            } else {
                source
                if showReason, item.sameEvent != nil { Badge(text: "同事件").fixedSize() }
            }
            Spacer(minLength: 6)
            ScoreRing(score: item.score)
            Button {
                favorites.toggle(item: item)
            } label: {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(saved ? palette.accent : palette.text4)
                    .symbolEffect(.bounce, value: saved)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -10).padding(.vertical, -8)
            .sensoryFeedback(.impact(weight: .light), trigger: saved)
            .accessibilityLabel(saved ? "取消收藏" : "收藏")
        }
    }
}

/// 列表裡的一張卡片：點進文章；按下有回饋，長按可以收藏、標已讀、用聽的、分享。
struct FeedCardLink: View {
    let item: FeedItem
    var group: GroupInfo? = nil
    var showReason = false
    var showTags = false
    var forceUnread = false
    var showDate = false

    var body: some View {
        NavigationLink(value: Route.item(id: item.id)) {
            FeedCard(item: item, group: group, showReason: showReason, showTags: showTags, forceUnread: forceUnread, showDate: showDate)
        }
        .buttonStyle(.pressable)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu { FeedCardMenu(item: item) }
        .scrollFade()
    }
}

/// 長按卡片的選單。
private struct FeedCardMenu: View {
    @Environment(FavoritesStore.self) private var favorites
    @Environment(ReadStore.self) private var readStore
    @Environment(SpeechPlayer.self) private var speech
    let item: FeedItem

    var body: some View {
        let saved = favorites.contains(item.id)
        let read = readStore.ids.contains(item.id)
        Button {
            favorites.toggle(item: item)
        } label: {
            Label(saved ? "取消收藏" : "收藏", systemImage: saved ? "bookmark.slash" : "bookmark")
        }
        Button {
            // 手動標記不算進閱讀足跡，只有真的點開文章才算。
            if read { readStore.markUnread(item.id) } else { readStore.markRead(item.id, counted: false) }
        } label: {
            Label(read ? "標為未讀" : "標為已讀", systemImage: read ? "circle" : "checkmark.circle")
        }
        Button {
            speech.play(SpeechQueue.featured([item]), title: "單則\(AppCopy.listen)", source: "card:\(item.id)")
        } label: {
            Label("\(AppCopy.listen)這一則", systemImage: "headphones")
        }
        ShareLink(item: AppConfig.webURL(forItem: item.id)) {
            Label("分享連結", systemImage: "square.and.arrow.up")
        }
    }
}
