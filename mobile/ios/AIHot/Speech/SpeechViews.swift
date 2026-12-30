import SwiftUI

// 用聽的時候的畫面：迷你播放列（貼在分頁列上方）、播放清單頁，以及各頁共用的耳機鈕。

/// 迷你播放列：有東西在播才出現，顯示目前這一則與播放控制；點左半邊打開播放清單。
struct MiniPlayerBar: View {
    @Environment(\.palette) private var palette
    @Environment(SpeechPlayer.self) private var speech
    let onOpen: () -> Void
    /// 連同上下留白佔的高度；畫在頁面底部的東西要讓出這麼多。
    static let height: CGFloat = 64

    var body: some View {
        if let item = speech.current {
            HStack(spacing: 4) {
                Button(action: onOpen) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .symbolEffect(.variableColor.iterative, isActive: speech.isPlaying)
                            .frame(width: 34, height: 34)
                            .background(palette.accentSoft, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(AppFont.ui(13.5, .semibold)).foregroundStyle(palette.text).lineLimit(1)
                            Text("\(speech.index + 1) / \(speech.queue.count) · \(speech.queueTitle)")
                                .font(AppFont.ui(11.5)).monospacedDigit().foregroundStyle(palette.text4).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(AppCopy.listen)中：\(item.title)")
                .accessibilityHint("打開播放清單")

                control(speech.isPlaying ? "pause.fill" : "play.fill", label: speech.isPlaying ? "暫停" : "繼續\(AppCopy.listen)") { speech.toggle() }
                control("forward.end.fill", label: "下一則") { speech.next() }
                control("xmark", label: "停止\(AppCopy.listen)") { speech.stop() }
            }
            .padding(.leading, 10).padding(.trailing, 4)
            .frame(height: 54)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surface)
                    .shadow(color: .black.opacity(palette.isDark ? 0.45 : 0.14), radius: 12, y: 4)
            }
            .overlay(alignment: .bottom) { MiniPlayerProgress().padding(.horizontal, 18) }
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.lineStrong, lineWidth: 1))
            .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func control(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.text)
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 播放列底部的細進度線。獨立成一個視圖：每唸一個詞進度就變，不必連整條播放列一起重畫。
private struct MiniPlayerProgress: View {
    @Environment(\.palette) private var palette
    @Environment(SpeechPlayer.self) private var speech

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(palette.accent)
                .frame(width: max(4, geo.size.width * speech.queueProgress), height: 2)
                .animation(.linear(duration: 0.2), value: speech.queueProgress)
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

/// 掛在每個分頁的 NavigationStack 外：有東西在播時把迷你播放列放在分頁列上方，推進去的頁面也看得到。
struct MiniPlayerInset: ViewModifier {
    @Environment(SpeechPlayer.self) private var speech
    @Environment(TabSignals.self) private var signals
    @State private var showQueue = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                MiniPlayerBar { showQueue = true }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.86), value: speech.isActive)
            .onChange(of: signals.linkOpens) { _, _ in showQueue = false }
            .sheet(isPresented: $showQueue) {
                NowPlayingSheet()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
    }
}

extension View {
    func miniPlayer() -> some View { modifier(MiniPlayerInset()) }
}

// MARK: 播放清單

/// 播放清單：目前這一則、進度、上一則／暫停／下一則、語速，以及整份佇列（點一則就跳過去）。
struct NowPlayingSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechPlayer.self) private var speech
    @Environment(DeepLinkRouter.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            NowPlayingHeader(openArticle: openArticle)
                .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 16)
            Rectangle().fill(palette.line).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(speech.queue.enumerated()), id: \.element.id) { i, item in
                            Button { speech.jump(to: i) } label: { row(i, item) }
                                .buttonStyle(.plain)
                                .id(item.id)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 8)
                }
                .onChange(of: speech.currentID) { _, id in
                    if let id { withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) } }
                }
                .onAppear {
                    if let id = speech.currentID { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .sheetChrome()
        .onChange(of: speech.isActive) { _, active in
            if !active { dismiss() }
        }
    }

    private func openArticle(_ id: String) {
        dismiss()
        router.pending = .item(id: id)
    }

    private func row(_ i: Int, _ item: SpeechItem) -> some View {
        let on = i == speech.index
        return HStack(alignment: .top, spacing: 12) {
            ZStack {
                if on {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent)
                        .symbolEffect(.variableColor.iterative, isActive: speech.isPlaying)
                } else {
                    Text("\(i + 1)").font(AppFont.mono(12.5, .semibold)).foregroundStyle(i < speech.index ? palette.text4.opacity(0.6) : palette.text4)
                }
            }
            .frame(width: 26, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(AppFont.ui(14.5, on ? .semibold : .regular)).lineSpacing(3)
                    .foregroundStyle(on ? palette.accent : i < speech.index ? palette.text4 : palette.text)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text(item.subtitle).font(AppFont.ui(12)).foregroundStyle(palette.text4).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if i < speech.queue.count - 1 { Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.leading, 38) }
        }
    }
}

/// 播放清單上半部：標題、進度、控制鈕、語速。
private struct NowPlayingHeader: View {
    @Environment(\.palette) private var palette
    @Environment(SpeechPlayer.self) private var speech
    let openArticle: (String) -> Void

    var body: some View {
        @Bindable var speech = speech
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Kicker(text: speech.queueTitle.isEmpty ? AppCopy.listen : speech.queueTitle)
                Spacer()
                Text("\(speech.index + 1) / \(max(1, speech.queue.count))")
                    .font(AppFont.mono(12.5, .semibold)).foregroundStyle(palette.text4)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(speech.current?.title ?? "")
                    .font(.system(size: 21, weight: .bold)).lineSpacing(4).foregroundStyle(palette.text)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Text(speech.current?.subtitle ?? "").font(AppFont.ui(13)).foregroundStyle(palette.text4).lineLimit(1)
                    if let id = speech.current?.itemID {
                        Button { openArticle(id) } label: {
                            HStack(spacing: 3) {
                                Text("看這一篇")
                                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                            }
                            .font(AppFont.ui(13, .medium)).foregroundStyle(palette.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.sunk)
                    Capsule().fill(palette.accent)
                        .frame(width: max(4, geo.size.width * speech.itemProgress))
                        .animation(.linear(duration: 0.2), value: speech.itemProgress)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)

            HStack(spacing: 0) {
                Spacer()
                roundButton("backward.end.fill", size: 46, label: "上一則") { speech.previous() }
                Spacer()
                Button { speech.toggle() } label: {
                    Image(systemName: speech.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(palette.accentContrast)
                        .frame(width: 66, height: 66)
                        .background(palette.accent, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(speech.isPlaying ? "暫停" : "繼續\(AppCopy.listen)")
                Spacer()
                roundButton("forward.end.fill", size: 46, label: "下一則") { speech.next() }
                Spacer()
            }
            .sensoryFeedback(.impact(weight: .light), trigger: speech.isPlaying)

            HStack(spacing: 12) {
                Text("語速").font(AppFont.ui(13)).foregroundStyle(palette.text3)
                PillTabs(items: SpeechText.rates.map { ($0.value, $0.label) }, selected: $speech.rate, fill: true, size: 32)
                Button { speech.stop() } label: {
                    Text("停止").font(AppFont.ui(13, .medium)).foregroundStyle(palette.hot)
                        .padding(.horizontal, 14).frame(height: 32)
                        .overlay(Capsule().strokeBorder(palette.hot.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func roundButton(_ systemName: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.text)
                .frame(width: size, height: size)
                .background(palette.sunk, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

// MARK: 耳機鈕

/// 導覽列上的耳機鈕：還沒播這一份時開始播，播的就是這一份時切換暫停／續播。
struct SpeakToolbarButton: View {
    @Environment(SpeechPlayer.self) private var speech
    /// 這一頁內容的佇列來源代號（與 SpeechPlayer.source 比對）。
    let source: String
    let start: () -> Void

    var body: some View {
        let mine = speech.isActive && speech.source == source
        Button {
            if mine { speech.toggle() } else { start() }
        } label: {
            Image(systemName: mine && speech.isPlaying ? "pause.circle" : "headphones")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(mine && speech.isPlaying ? "暫停\(AppCopy.listen)" : AppCopy.listen)
    }
}
