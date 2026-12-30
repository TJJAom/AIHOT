import SwiftUI

/// 文章頁的捲動進度。獨立成可觀察物件：捲動時只有頂端那條進度線重畫，內文不必跟著重算。
@Observable
final class ReadProgress {
    var value: CGFloat = 0
}

struct ItemDetailView: View {
    @Environment(\.palette) private var palette
    @Environment(FavoritesStore.self) private var favorites
    @Environment(ReadStore.self) private var readStore
    @Environment(ThemeStore.self) private var themeStore
    @Environment(ReadingQueue.self) private var queue
    @Environment(SpeechPlayer.self) private var speech

    /// 正在看的這一篇，一開始是點進來的那一篇。「接著讀」在原地換成下一篇，連看幾篇之後，返回一次就回到列表。
    @State private var itemID: String
    @State private var state: LoadState<SiteItemDetail> = .idle
    @State private var blocks: [HTMLBlock] = []
    @State private var summary: [InlineRun] = []
    @State private var readingMinutes = 0
    @State private var showOutline = false
    @State private var showReading = false
    @State private var shareCard: ShareCardContent?
    @State private var progress = ReadProgress()
    /// 小卡正在解釋的名詞，和從小卡開的網頁。
    @State private var term: ArticleTerm?
    @State private var webPage: WebLink?

    init(itemID: String) { _itemID = State(initialValue: itemID) }

    private var speechSource: String { "item:\(itemID)" }

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                ArticleSkeleton()
            case let .failed(error):
                ErrorStateView(error: error) { await load() }
            case let .loaded(item):
                content(item).id(item.id)
            }
        }
        .themedBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let item = state.value {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let saved = favorites.contains(item.id)
                    Button {
                        favorites.toggle(item: item.asFeedItem)
                    } label: {
                        Image(systemName: saved ? "bookmark.fill" : "bookmark").symbolEffect(.bounce, value: saved)
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: saved)
                    .accessibilityLabel(saved ? "取消收藏" : "收藏")
                    SpeakToolbarButton(source: speechSource) {
                        speech.play(SpeechQueue.article(item, blocks: blocks), title: "文章\(AppCopy.listen)", source: speechSource)
                    }
                    moreMenu(item)
                }
            }
        }
        .sheet(isPresented: $showReading) { ReadingSettingsSheet() }
        .sheet(item: $shareCard) { card in ShareCardSheet(content: card) }
        .fullScreenCover(item: $webPage) { link in WebPage(link: link).ignoresSafeArea() }
        .task(id: itemID) { await load() }
    }

    /// 右上角「更多」：目錄、字級與外觀、分享連結與圖卡、開啟原文。
    private func moreMenu(_ item: SiteItemDetail) -> some View {
        Menu {
            if !item.outline.isEmpty {
                Button { showOutline = true } label: { Label("目錄", systemImage: "list.bullet.indent") }
            }
            Button { showReading = true } label: { Label("字級與外觀", systemImage: "textformat.size") }
            Divider()
            ShareLink(item: AppConfig.webURL(forItem: item.id)) { Label("分享連結", systemImage: "square.and.arrow.up") }
            Button { shareCard = .item(item) } label: { Label("分享圖卡", systemImage: "photo.on.rectangle") }
            if let url = URL(string: item.links.original) {
                Button { openExternal(url) } label: { Label("開啟原文", systemImage: "safari") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("更多")
    }

    private func load() async {
        guard state.value == nil else { return }
        let id = itemID
        state = .loading
        do {
            let item = try await APIClient.shared.item(id: id)
            let html = item.hasReadableBody ? item.body?.zh : nil
            let base = AppConfig.apiBaseURL
            let marked = await Task.detached(priority: .userInitiated) {
                TermMarks.mark(item.terms, summary: item.summary ?? "", blocks: html.map { HTMLBlockParser.parse($0, baseURL: base) } ?? [])
            }.value
            // 還在讀的時候已經換到下一篇：這一份不用了。
            guard id == itemID else { return }
            summary = marked.summary
            blocks = marked.blocks
            readingMinutes = ReadingMath.minutes(characters: (item.summary?.count ?? 0) + blocks.reduce(0) { $0 + $1.characterCount })
            state = .loaded(item)
            readStore.markRead(item.id, category: item.category)
            #if DEBUG
            if let index = DebugScreen.termIndex, item.terms.indices.contains(index) { term = item.terms[index] }
            #endif
        } catch {
            guard id == itemID else { return }
            state = .failed(error)
        }
    }

    /// 接著讀：使用者剛才那份列表裡的下一篇，先找還沒讀過的。
    private func nextEntry(after id: String) -> ReadingQueue.Entry? {
        queue.next(after: id) { !readStore.ids.contains($0.id) } ?? queue.next(after: id)
    }

    /// 點了文章裡的名詞：開它的小卡；再點一次同一個就收起來。
    private func toggle(_ id: Int, in item: SiteItemDetail) {
        withAnimation(.spring(duration: 0.35)) {
            term = term?.id == id ? nil : item.terms.first { $0.id == id }
        }
    }

    private func open(_ next: ReadingQueue.Entry) {
        withAnimation(.easeInOut(duration: 0.25)) {
            term = nil
            state = .loading
            progress.value = 0
            itemID = next.id
        }
    }

    @ViewBuilder
    private func content(_ item: SiteItemDetail) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(item)

                    if item.hasReadableBody {
                        // 「文章內容 · AI 重點整理」分隔與說明（網頁版 item.tsx）
                        VStack(alignment: .leading, spacing: 8) {
                            Text("文章內容 · \(item.body?.zhKind == "reading" ? "AI 重點整理" : item.body?.zhKind == "translation" ? "繁體翻譯" : "原文")")
                                .font(AppFont.ui(12.5, .medium)).foregroundStyle(palette.text4)
                            if item.body?.zhKind == "reading" {
                                Text("依來源材料整理重點、背景與細節，並非原文全文或逐字翻譯；完整報導請閱讀原文。")
                                    .font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                            }
                        }
                        .padding(.top, 20).padding(.bottom, 28)
                        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
                        .padding(.top, 24)

                        ArticleBodyView(blocks: blocks)
                        if item.body?.complete == false {
                            noticeCard(icon: "hourglass", text: "這篇的繁體整理尚未完成，稍後會自動補齊。").padding(.top, 20)
                        }
                    } else {
                        noticeCard(icon: item.readingMode == "summary-only" ? "lock" : "clock",
                                   text: item.readingMode == "summary-only"
                                   ? "來源僅授權顯示摘要，完整內容請看原文。"
                                   : "繁體閱讀內文尚未備妥（來源正文待確認），目前先顯示導讀摘要。")
                            .padding(.top, 24)
                    }

                    footer(item)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8).padding(.bottom, 40)
            }
            .environment(\.termTap, TermTap(current: term?.id) { id in toggle(id, in: item) })
            .trackingReadProgress(progress)
            .overlay(alignment: .top) { ReadProgressBar(progress: progress) }
            // 用 safeAreaInset：小卡開著時照樣能捲到最底，「接著讀」不會被蓋住。
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let term {
                    TermCard(term: term, openPage: { webPage = $0 }, close: { withAnimation(.spring(duration: 0.3)) { self.term = nil } })
                        .padding(.horizontal, 10).padding(.bottom, speech.current == nil ? 8 : 8 + MiniPlayerBar.height)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showOutline) {
                OutlineSheet(outline: item.outline) { anchor in
                    showOutline = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { proxy.scrollTo(anchor, anchor: .top) } }
                }
                .presentationDetents([.medium])
            }
        }
    }

    /// 分類與評分、標題、原題、來源行、AI 導讀、推薦理由。
    private func header(_ item: SiteItemDetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                CategoryChip(key: item.category).fixedSize()
                if item.selected { Badge(text: "精選", tone: .selected, dot: true).fixedSize() }
                Spacer(minLength: 6)
                ScoreRing(score: item.score, size: 34)
            }
            .frame(minHeight: 34)

            ReadingText(item.title, size: 26, weight: .bold, lineSpacing: 6, tracking: -0.3)
                .padding(.top, 12)
            if let original = item.originalTitle, original != item.title {
                ReadingText(original, size: 14.5, lineSpacing: 4, color: palette.text4)
                    .padding(.top, 8)
            }

            FlowLayout(spacing: 6) {
                Text(item.source.name).font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text)
                if let author = item.author, !author.isEmpty { Text("· \(author)").lineLimit(1) }
                Text("· \(DateText.full(item.publishedAt ?? item.timelineAt))").font(AppFont.mono(12, .regular))
                Text("· 約 \(readingMinutes) 分鐘讀完")
            }
            .font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
            .padding(.top, 12)

            if item.summary?.isEmpty == false {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold))
                        Text("AI 導讀").font(AppFont.ui(12.5, .semibold))
                    }
                    .foregroundStyle(palette.accent)
                    ReadingText(summary, size: 17.5 * CGFloat(themeStore.fontScale), lineSpacing: 9)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(radius: 16, tint: palette.accentSoft)
                .padding(.top, 22)
            }

            if let reason = item.reason, !reason.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "sparkle").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accent)
                    ReadingText("推薦理由：\(reason)", size: 13.5, lineSpacing: 5, color: palette.note)
                }
                .padding(.top, 16)
            }
        }
    }

    private func footer(_ item: SiteItemDetail) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let url = URL(string: item.links.original) {
                Button {
                    openExternal(url)
                } label: {
                    HStack(spacing: 6) { Text("開啟原文"); Image(systemName: "arrow.up.right.square").font(.system(size: 13)) }
                        .font(AppFont.ui(14.5, .medium))
                        .foregroundStyle(palette.text)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(palette.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.pressable)
                .padding(.top, 8)
            }

            VStack(alignment: .leading, spacing: 12) {
                if !item.topics.isEmpty {
                    metaRow("主題") {
                        FlowLayout(spacing: 6) {
                            ForEach(item.topics) { t in
                                NavigationLink(value: Route.topic(slug: t.slug)) { Badge(text: t.name) }.buttonStyle(.pressable)
                            }
                        }
                    }
                }
                if !item.tags.isEmpty {
                    metaRow("標籤") {
                        FlowLayout(spacing: 6) { ForEach(item.tags, id: \.self) { Badge(text: "#\($0)") } }
                    }
                }
            }
            .padding(.top, 8)

            if let group = item.group, group.reportCount > 1 {
                NavigationLink(value: Route.group(factId: group.factId, title: item.story?.title ?? item.title)) {
                    linkRow("同一事件的 \(group.reportCount) 篇報導", icon: "doc.on.doc")
                }.buttonStyle(.pressable)
            }
            if let story = item.story {
                NavigationLink(value: Route.story(publicId: story.publicId)) {
                    linkRow("事件：\(story.title)", icon: "flame")
                }.buttonStyle(.pressable)
            }
            ForEach(item.relatedStories.filter { $0.publicId != item.story?.publicId }.prefix(3)) { related in
                NavigationLink(value: Route.story(publicId: related.publicId)) {
                    linkRow("相關事件：\(related.title)", icon: "link")
                }.buttonStyle(.pressable)
            }

            if let next = nextEntry(after: item.id) {
                Button { open(next) } label: { nextRow(next) }
                    .buttonStyle(.pressable)
                    .padding(.top, 10)
                    .accessibilityLabel("接著讀：\(next.title)")
            }
        }
        .padding(.top, 28)
        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
        .padding(.top, 24)
    }

    /// 最底下的「接著讀」。
    private func nextRow(_ next: ReadingQueue.Entry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("接著讀").font(AppFont.ui(12, .semibold)).foregroundStyle(palette.accent)
                Text(next.title)
                    .font(AppFont.ui(15.5, .semibold)).lineSpacing(3)
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                Text(next.source).font(AppFont.ui(12)).foregroundStyle(palette.text4).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.right.circle.fill")
                .font(.system(size: 28)).foregroundStyle(palette.accent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: 16)
    }

    private func metaRow<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text)
            value()
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.line).frame(height: 1) }
    }

    private func linkRow(_ text: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(palette.accent)
            Text(text).font(AppFont.ui(14.5, .medium)).foregroundStyle(palette.text).lineLimit(2).multilineTextAlignment(.leading)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text4)
        }
        .padding(14)
        .cardSurface(radius: 12)
        .contentShape(Rectangle())
    }

    private func noticeCard(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(palette.accent)
            Text(text).font(AppFont.ui(13.5)).lineSpacing(4).foregroundStyle(palette.text3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.sunk, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// 文章頁頂端的閱讀進度線（iOS 18 起才量得到捲動位置；iOS 17 不顯示）。
private struct ReadProgressBar: View {
    @Environment(\.palette) private var palette
    let progress: ReadProgress

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(palette.accent)
                .frame(width: geo.size.width * progress.value, height: 2.5)
        }
        .frame(height: 2.5)
        .opacity(progress.value > 0.01 ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private extension View {
    /// 把捲動進度（0 到 1，取到 0.5%）寫進 progress。
    @ViewBuilder func trackingReadProgress(_ progress: ReadProgress) -> some View {
        if #available(iOS 18, *) {
            onScrollGeometryChange(for: CGFloat.self) { geo in
                // containerSize 不含導覽列與分頁列的內距（iOS 27 實測）；再加一次內距的話，捲到底只會走到八成多。
                let distance = geo.contentSize.height - geo.containerSize.height
                guard distance > 40 else { return 0 }
                let ratio = (geo.contentOffset.y + geo.contentInsets.top) / distance
                return (min(1, max(0, ratio)) * 200).rounded() / 200
            } action: { _, value in
                progress.value = value
            }
        } else {
            self
        }
    }
}

/// 文章還在讀取時的樣子：標題、來源與幾行內文的灰塊。
private struct ArticleSkeleton: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            bar(width: 64, height: 20)
            bar(width: nil, height: 26)
            bar(width: 220, height: 26)
            bar(width: 180, height: 12).padding(.bottom, 10)
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.sunk).frame(height: 150)
            ForEach(0..<5, id: \.self) { _ in bar(width: nil, height: 13) }
            bar(width: 200, height: 13)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(pulse ? 0.5 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.85).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("載入中")
    }

    private func bar(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(palette.sunk)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

/// 字級與外觀：在文章裡直接調，不用回「我的」。
struct ReadingSettingsSheet: View {
    @Environment(\.palette) private var palette
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.dismiss) private var dismiss

    private static let range: ClosedRange<Double> = 0.85...1.5

    var body: some View {
        @Bindable var store = themeStore
        let scale = CGFloat(store.fontScale)
        let theme = store.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("預覽").font(AppFont.ui(12, .semibold)).foregroundStyle(palette.text4)
                        Text(AppCopy.readingSample)
                            .font(.system(size: 17 * scale)).lineSpacing(6 * scale)
                            .foregroundStyle(palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("內文字級").font(AppFont.ui(14, .semibold)).foregroundStyle(palette.text)
                            Spacer()
                            Text("\(Int((store.fontScale * 100).rounded()))%")
                                .font(AppFont.mono(13, .medium)).foregroundStyle(palette.text3)
                        }
                        HStack(spacing: 6) {
                            stepButton("textformat.size.smaller", label: "縮小", by: -0.05)
                            Slider(value: $store.fontScale, in: Self.range, step: 0.05)
                                .accessibilityLabel("內文字級")
                            stepButton("textformat.size.larger", label: "放大", by: 0.05)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("深淺色").font(AppFont.ui(14, .semibold)).foregroundStyle(palette.text)
                        PillTabs(items: AppearanceMode.allCases.map { ($0, $0.title) }, selected: $store.appearance, fill: true, size: 38)
                        if !theme.supportsBoth {
                            Text("目前的主題「\(theme.name)」只有\(theme.light == nil ? "深色" : "淺色")，這個設定對它沒有作用。")
                                .font(AppFont.ui(12)).foregroundStyle(palette.text4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(20)
            }
            .background(palette.background)
            .navigationTitle("字級與外觀")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheetChrome()
    }

    private func stepButton(_ symbol: String, label: String, by delta: Double) -> some View {
        Button {
            let next = ((themeStore.fontScale + delta) * 20).rounded() / 20
            themeStore.fontScale = min(Self.range.upperBound, max(Self.range.lowerBound, next))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(palette.text2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct OutlineSheet: View {
    @Environment(\.palette) private var palette
    let outline: [OutlineEntry]
    let jump: (String) -> Void

    var body: some View {
        NavigationStack {
            List(outline) { entry in
                Button { jump(entry.id) } label: {
                    Text(entry.text)
                        .font(AppFont.ui(15, entry.level <= 2 ? .medium : .regular))
                        .padding(.leading, CGFloat(max(0, entry.level - 2)) * 16)
                        .foregroundStyle(palette.text)
                }
                .listRowBackground(palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("目錄")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheetChrome()
    }
}

/// 同一事件的其他報導（/api/site/groups/:factId/reports）。
struct GroupReportsView: View {
    @Environment(\.palette) private var palette
    let factId: String
    let title: String
    @State private var state: LoadState<GroupReportsResponse> = .idle

    var body: some View {
        Group {
            switch state {
            case .idle, .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(error): ErrorStateView(error: error) { await load() }
            case let .loaded(res):
                List(res.reports) { r in
                    NavigationLink(value: Route.item(id: r.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.title).foregroundStyle(palette.text)
                            SourceLine(source: r.source.name, at: r.timelineAt, relative: true)
                        }
                    }
                    .listRowBackground(palette.surface)
                }
            }
        }
        .themedBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard state.value == nil else { return }
        state = .loading
        do { state = .loaded(try await APIClient.shared.groupReports(factId: factId)) }
        catch { state = .failed(error) }
    }
}
