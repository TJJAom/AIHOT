import SwiftUI

/// 速覽：把精選一張一張滑著看（標題、摘要、推薦理由、AI 評分環）。
/// 左右滑換下一則；按耳機可以邊聽邊自動翻頁；「閱讀全文」推進文章頁。
struct DeckView: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(FavoritesStore.self) private var favorites
    @Environment(SpeechPlayer.self) private var speech

    /// 開啟當下的精選快照；速覽期間不跟著列表變動。
    let cards: [TimelineCard]
    @State private var index = 0

    private static let speechSource = "deck"
    private var speakingDeck: Bool { speech.isActive && speech.source == Self.speechSource }
    private var card: TimelineCard? { cards.indices.contains(index) ? cards[index] : nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topBar
                DeckProgress(count: cards.count, index: index)
                    .padding(.horizontal, 16).padding(.top, 4)
                TabView(selection: $index) {
                    ForEach(Array(cards.enumerated()), id: \.element.key) { i, card in
                        DeckPage(card: card, number: i + 1).tag(i)
                    }
                    DeckEndPage(count: cards.count) { dismiss() }.tag(cards.count)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                // 最後一頁沒有對應的文章，按鈕隱藏但保留高度：翻過去時中間的卡片才不會忽然變高。
                if let shown = card ?? cards.last {
                    bottomBar(shown)
                        .opacity(card == nil ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: card == nil)
                        .allowsHitTesting(card != nil)
                        .accessibilityHidden(card == nil)
                }
            }
            .background(DeckBackdrop().ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.selection, trigger: index)
            .onChange(of: index) { _, new in syncSpeech(to: new) }
            .onChange(of: speech.currentID) { _, id in follow(id) }
            #if DEBUG
            .onAppear { if index == 0 { index = min(DebugScreen.index, cards.count) } }
            #endif
            .appDestinations()
        }
    }

    // MARK: 上下兩條

    private var topBar: some View {
        HStack(spacing: 12) {
            HeaderIconButton(systemName: "xmark", label: "關閉速覽") { dismiss() }
            VStack(alignment: .leading, spacing: 1) {
                Text("精選速覽").font(AppFont.ui(16, .bold)).foregroundStyle(palette.text)
                Text("\(min(index + 1, cards.count)) / \(cards.count)")
                    .font(AppFont.mono(12, .semibold)).foregroundStyle(palette.text4)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            HeaderIconButton(systemName: speakingDeck && speech.isPlaying ? "pause.fill" : "headphones",
                             label: speakingDeck && speech.isPlaying ? "暫停\(AppCopy.listen)" : "邊聽邊看",
                             active: speakingDeck) { toggleSpeech() }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private func bottomBar(_ card: TimelineCard) -> some View {
        let saved = favorites.contains(card.item.id)
        return HStack(spacing: 10) {
            Button { favorites.toggle(item: card.item) } label: {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(saved ? palette.accent : palette.text2)
                    .symbolEffect(.bounce, value: saved)
                    .frame(width: 50, height: 50)
                    .background(palette.surface, in: Circle())
                    .overlay(Circle().strokeBorder(palette.lineStrong, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
            .sensoryFeedback(.impact(weight: .light), trigger: saved)
            .accessibilityLabel(saved ? "取消收藏" : "收藏")

            ShareLink(item: AppConfig.webURL(forItem: card.item.id)) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.text2)
                    .frame(width: 50, height: 50)
                    .background(palette.surface, in: Circle())
                    .overlay(Circle().strokeBorder(palette.lineStrong, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("分享")

            NavigationLink(value: Route.item(id: card.item.id)) {
                HStack(spacing: 6) {
                    Text("閱讀全文")
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .font(AppFont.ui(16, .semibold))
                .foregroundStyle(palette.accentContrast)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(palette.accent, in: Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
    }

    // MARK: 和聲音同步

    private func toggleSpeech() {
        guard let card else { return }
        let id = card.item.id
        if speakingDeck {
            if speech.isPlaying { speech.pause() }
            else if speech.currentID == id { speech.resume() }
            else { speech.jump(toID: id) }
        } else {
            let items = SpeechQueue.featured(cards.map(\.item))
            let start = items.firstIndex { $0.id == id } ?? 0
            speech.play(items, title: "精選速覽", source: Self.speechSource, startAt: start)
        }
    }

    /// 手動滑到另一張：正在唸就跟著跳過去（暫停中不自動開始）。
    private func syncSpeech(to new: Int) {
        guard speakingDeck, speech.isPlaying, cards.indices.contains(new) else { return }
        let id = cards[new].item.id
        if speech.currentID != id { speech.jump(toID: id) }
    }

    /// 唸到下一則：畫面跟著翻頁。
    private func follow(_ id: String?) {
        guard speakingDeck, let id, let i = cards.firstIndex(where: { $0.item.id == id }), i != index else { return }
        withAnimation(.easeInOut(duration: 0.3)) { index = i }
    }
}

// MARK: 一張卡片

private struct DeckPage: View {
    @Environment(\.palette) private var palette
    let card: TimelineCard
    let number: Int

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content
                    .padding(22)
                    .frame(maxWidth: .infinity, minHeight: max(0, geo.size.height - 24), alignment: .topLeading)
                    .cardSurface(radius: 22)
                    .background {
                        // 速覽的卡片一律浮起來，不管主題的卡片是不是平的。
                        RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface)
                            .shadow(color: .black.opacity(palette.isDark ? 0.4 : 0.08), radius: 14, y: 6)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var content: some View {
        let item = card.item
        let reason = item.reason ?? ""
        // 不是每一則都有推薦理由；沒有的卡片字大一點，下半張才不會空著。
        let roomy = reason.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(format: "%02d", number))
                        .font(.system(size: 44, weight: .black)).monospacedDigit().tracking(-1)
                        .foregroundStyle(palette.accent)
                    HStack(spacing: 6) {
                        Text(item.source.name).font(AppFont.ui(13, .semibold)).foregroundStyle(palette.text2).lineLimit(1)
                        Text("·")
                        Text(DateText.relative(item.timelineAt)).lineLimit(1)
                    }
                    .font(AppFont.ui(13)).foregroundStyle(palette.text4)
                }
                Spacer(minLength: 8)
                ScoreRing(score: item.score, size: 68, labeled: true)
            }

            HStack(spacing: 6) {
                if item.selected { Badge(text: "精選", tone: .selected, dot: true) }
                if item.channel == "firstParty" { Badge(text: "一手", tone: .accent) }
                CategoryChip(key: item.category)
            }
            .padding(.top, 16)

            Text(item.title)
                .font(.system(size: roomy ? 29 : 27, weight: .black)).lineSpacing(6).tracking(-0.3)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)

            if let summary = item.summary, !summary.isEmpty {
                Text(summary)
                    .font(AppFont.ui(roomy ? 18 : 16.5)).lineSpacing(roomy ? 10 : 9)
                    .foregroundStyle(palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
            }

            if let group = card.group, group.additionalSourceCount > 0 || group.reportCount > 1 {
                Text("另外 \(max(group.additionalSourceCount, group.reportCount - 1)) 家也報道了")
                    .font(AppFont.ui(13, .medium)).foregroundStyle(palette.accent)
                    .padding(.top, 10)
            }

            Spacer(minLength: 20)

            if roomy {
                Rectangle().fill(palette.line).frame(height: 1)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "推薦理由")
                    Text(reason)
                        .font(AppFont.ui(15)).lineSpacing(6)
                        .foregroundStyle(palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !item.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(item.tags.prefix(5), id: \.self) { Badge(text: "#\($0)") }
                }
                .padding(.top, 14)
            }
        }
    }
}

/// 最後一頁：看完了。
private struct DeckEndPage: View {
    @Environment(\.palette) private var palette
    let count: Int
    let close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 54)).foregroundStyle(palette.accent)
            Text("這 \(count) 則精選看完了").font(.system(size: 22, weight: .black)).foregroundStyle(palette.text)
            Text("想細讀的可以往回滑，按「閱讀全文」；也可以到日報看今天的整理。")
                .font(AppFont.ui(14.5)).lineSpacing(5).foregroundStyle(palette.text3).multilineTextAlignment(.center)
            Button(action: close) {
                Text("回到精選").font(AppFont.ui(16, .semibold)).foregroundStyle(palette.accentContrast)
                    .padding(.horizontal, 28).frame(height: 48)
                    .background(palette.accent, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: 進度與背景

/// 頂端進度：則數少時一則一格，多了改成一條連續的進度線。
private struct DeckProgress: View {
    @Environment(\.palette) private var palette
    let count: Int
    let index: Int

    var body: some View {
        Group {
            if count <= 24 {
                HStack(spacing: 3) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule().fill(i <= index ? palette.accent : palette.lineStrong).frame(height: 3)
                    }
                }
            } else {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.lineStrong)
                        Capsule().fill(palette.accent)
                            .frame(width: geo.size.width * CGFloat(min(index + 1, count)) / CGFloat(max(1, count)))
                    }
                }
                .frame(height: 3)
            }
        }
        .animation(.easeOut(duration: 0.2), value: index)
        .accessibilityHidden(true)
    }
}

/// 背景：主題自己的頁面背景，再加兩團很淡的光（強調色與熱點色），每個主題看起來都不一樣。
private struct DeckBackdrop: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            ThemeBackdrop()
            RadialGradient(colors: [palette.accent.opacity(0.2), palette.accent.opacity(0)],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
            RadialGradient(colors: [palette.hot.opacity(0.1), palette.hot.opacity(0)],
                           center: .bottomLeading, startRadius: 0, endRadius: 380)
        }
    }
}
