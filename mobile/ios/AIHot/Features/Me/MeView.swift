import SwiftUI

/// 「我的」分頁：閱讀足跡、收藏、外觀、播報、通知、關於。
struct MeView: View {
    @Environment(\.palette) private var palette
    @Environment(FavoritesStore.self) private var favorites
    @Environment(ThemeStore.self) private var themeStore
    @Environment(PushManager.self) private var push
    @Environment(SpeechPlayer.self) private var speech
    @Environment(TabSignals.self) private var signals
    @State private var appIcon = AppIconChoice.current
    @State private var showWhatsNew = false
    @State private var voiceName = ""

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ReadingStatsCard().id("me-top")
                    favoritesSection.id("me-favorites")
                    appearanceSection.id("me-appearance")
                    speechSection.id("me-speech")
                    notificationSection
                    aboutSection.id("me-about")
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
            }
            .onChange(of: signals.count(.me)) { _, _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("me-top", anchor: .top) }
            }
            #if DEBUG
            .task {
                guard let anchor = DebugScreen.anchor else { return }
                try? await Task.sleep(for: .milliseconds(400))
                proxy.scrollTo(anchor, anchor: .top)
            }
            #endif
        }
        .themedBackground()
        .rootChrome("我的")
        .onAppear { appIcon = AppIconChoice.current }
        // 查系統語音清單要一點時間，畫面出來後再查。
        .task { voiceName = speech.voiceQualityName }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewSheet().presentationDragIndicator(.visible)
        }
    }

    // MARK: 收藏

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("收藏").font(AppFont.ui(13, .semibold)).foregroundStyle(palette.text3)
                Spacer()
                if !favorites.entries.isEmpty {
                    NavigationLink(value: Route.favorites) {
                        HStack(spacing: 3) {
                            Text("全部 \(favorites.entries.count) 篇")
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        }
                        .font(AppFont.ui(13, .medium)).foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if favorites.entries.isEmpty {
                    HStack(spacing: 12) {
                        IconTile(systemName: "bookmark")
                        Text("在卡片或文章頁按書籤就會收進這裡；目前只存在這台裝置。")
                            .font(AppFont.ui(13.5)).lineSpacing(4).foregroundStyle(palette.text3)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                } else {
                    let recent = Array(favorites.entries.prefix(3))
                    ForEach(recent) { entry in
                        NavigationLink(value: Route.item(id: entry.id)) {
                            FavoriteRow(entry: entry, divider: entry.id != recent.last?.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .cardSurface(palette, radius: 14)
        }
    }

    // MARK: 設定

    private var appearanceSection: some View {
        SettingsCard(title: "外觀") {
            NavigationLink(value: Route.themes) {
                SettingsRow(icon: "paintpalette", title: "主題", chevron: true) {
                    HStack(spacing: 3) {
                        ForEach(Array(themeStore.theme.swatch.enumerated()), id: \.offset) { _, c in
                            Circle().fill(c).frame(width: 12, height: 12)
                                .overlay(Circle().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                        }
                    }
                    SettingsValue(text: themeStore.theme.name)
                }
            }
            .buttonStyle(.plain)
            NavigationLink(value: Route.appIcon) {
                SettingsRow(icon: "app.badge", title: "App 圖示", chevron: true) {
                    Image(appIcon.previewName).resizable().frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    SettingsValue(text: appIcon.title)
                }
            }
            .buttonStyle(.plain)
            VStack(spacing: 2) {
                SettingsRow(icon: "textformat.size", title: "內文字級", divider: false) {
                    Text("\(Int((themeStore.fontScale * 100).rounded()))%")
                        .font(AppFont.mono(13.5, .semibold)).foregroundStyle(palette.text4)
                }
                Slider(value: Binding(get: { themeStore.fontScale }, set: { themeStore.fontScale = $0 }), in: 0.85...1.5, step: 0.05)
                    .tint(palette.accent)
                    .padding(.horizontal, 14).padding(.bottom, 12)
                    .accessibilityLabel("內文字級")
            }
        }
    }

    private var speechSection: some View {
        SettingsCard(title: "播報", footer: "文章、日報和精選都可以用聽的（耳機圖示）。想要更自然的聲音，到 iPhone 的「設定 → 輔助使用 → 語音內容 → 聲音 → 中文（台灣）」下載標示「優化」或「高品質」的語音，日耕會自動改用。") {
            VStack(alignment: .leading, spacing: 10) {
                SettingsRow(icon: "speedometer", title: "語速", divider: false) {
                    if !voiceName.isEmpty { SettingsValue(text: "目前語音：\(voiceName)") }
                }
                PillTabs(items: SpeechText.rates.map { ($0.value, $0.label) },
                         selected: Binding(get: { speech.rate }, set: { speech.rate = $0 }), fill: true, size: 34)
                    .padding(.horizontal, 14).padding(.bottom, 14)
            }
        }
    }

    private var notificationSection: some View {
        SettingsCard(title: "通知") {
            NavigationLink(value: Route.notifications) {
                SettingsRow(icon: "bell", title: "新文章通知", divider: false, chevron: true) {
                    SettingsValue(text: pushStatusText)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutSection: some View {
        SettingsCard(title: "關於") {
            Button { showWhatsNew = true } label: {
                SettingsRow(icon: "sparkles", title: "這一版的新功能", chevron: true)
            }
            .buttonStyle(.plain)
            Link(destination: AppConfig.apiBaseURL) {
                SettingsRow(icon: "globe", title: "日耕 AI 熱點 網站", chevron: true)
            }
            Link(destination: AppConfig.apiBaseURL.appendingPathComponent("privacy")) {
                SettingsRow(icon: "hand.raised", title: "隱私權說明", chevron: true)
            }
            Link(destination: AppConfig.apiBaseURL.appendingPathComponent("terms")) {
                SettingsRow(icon: "doc.text", title: "使用規則", chevron: true)
            }
            SettingsRow(icon: "info.circle", title: "版本", divider: false) {
                SettingsValue(text: AppConfig.userAgent.replacingOccurrences(of: "AIHot-iOS/", with: ""))
            }
        }
    }

    private var pushStatusText: String {
        if !push.enabled { return "已關閉" }
        switch push.status {
        case .registered: return "已開啟"
        case .authorized: return "登錄中"
        case .denied: return "系統未允許"
        case .notConfigured: return "尚未設定"
        case .failed: return "失敗"
        case .unknown: return "未設定"
        }
    }
}

/// 收藏的一列：標題兩行、來源與收藏日期。
struct FavoriteRow: View {
    @Environment(\.palette) private var palette
    let entry: FavoritesStore.Entry
    var divider = true

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.timeZone = DateText.zone
        f.dateFormat = "M月d日"
        return f
    }()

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
                    Text("\(Self.dateFormatter.string(from: entry.savedAt)) 收藏")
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

// MARK: 閱讀足跡

/// 閱讀足跡：連續天數、最近七天、累計，以及最近七天每天讀幾篇的長條。
struct ReadingStatsCard: View {
    @Environment(\.palette) private var palette
    @Environment(ReadStore.self) private var readStore
    @State private var grown = false

    var body: some View {
        let today = DateText.todayKey
        let days = ReadingMath.lastDays(7, daily: readStore.daily, today: today)
        let peak = max(1, days.map(\.count).max() ?? 1)
        let top = ReadingMath.topCategories(readStore.categories, limit: 3)

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Kicker(text: "閱讀足跡")
                Spacer()
                if readStore.streak >= 2 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.system(size: 11))
                        Text("連續 \(readStore.streak) 天")
                    }
                    .font(AppFont.ui(12, .semibold)).foregroundStyle(palette.hot)
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(palette.hotSoft, in: Capsule())
                }
            }

            HStack(alignment: .top, spacing: 0) {
                stat("\(readStore.streak)", unit: "天", label: "連續閱讀")
                Rectangle().fill(palette.line).frame(width: 1, height: 38)
                stat("\(readStore.weekCount)", unit: "篇", label: "最近七天").padding(.leading, 16)
                Rectangle().fill(palette.line).frame(width: 1, height: 38)
                stat("\(readStore.total)", unit: "篇", label: "累計讀過").padding(.leading, 16)
            }

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(days, id: \.day) { entry in
                    VStack(spacing: 6) {
                        Text(entry.count > 0 ? "\(entry.count)" : " ")
                            .font(AppFont.mono(10.5, .semibold))
                            .foregroundStyle(entry.day == today ? palette.accent : palette.text4)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(barColor(entry.count, isToday: entry.day == today))
                            .frame(height: barHeight(entry.count, peak: peak))
                        Text(entry.day == today ? "今天" : DateText.weekdayShort(entry.day).replacingOccurrences(of: "週", with: ""))
                            .font(AppFont.ui(10.5, entry.day == today ? .semibold : .regular))
                            .foregroundStyle(entry.day == today ? palette.accent : palette.text4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("最近七天共讀了 \(readStore.weekCount) 篇")

            if readStore.total == 0 {
                Text("打開任何一篇文章，就會開始記錄。").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
            } else if !top.isEmpty {
                HStack(spacing: 6) {
                    Text("最常讀").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                    ForEach(top, id: \.key) { entry in
                        Badge(text: "\(Category.label(for: entry.key) ?? entry.key) \(entry.count)", tone: .accent)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                palette.surface
                RadialGradient(colors: [palette.accentSoft, palette.accent.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: 280)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) { grown = true } }
    }

    private func barColor(_ count: Int, isToday: Bool) -> Color {
        if count == 0 { return palette.sunk }
        return isToday ? palette.accent : palette.accent.opacity(0.45)
    }

    /// 長條高度：最多的那天 56pt，其他依比例；出現時由矮長高。
    private func barHeight(_ count: Int, peak: Int) -> CGFloat {
        if count == 0 { return 4 }
        let full = 56 * CGFloat(count) / CGFloat(max(1, peak))
        return max(8, grown ? full : full * 0.1)
    }

    private func stat(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 28, weight: .black)).monospacedDigit().foregroundStyle(palette.text)
                    .contentTransition(.numericText())
                Text(unit).font(AppFont.ui(12)).foregroundStyle(palette.text4)
            }
            Text(label).font(AppFont.ui(12)).foregroundStyle(palette.text4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
