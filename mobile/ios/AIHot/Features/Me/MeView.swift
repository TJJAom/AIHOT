import SwiftUI

/// 「我的」分頁：閱讀足跡、收藏、外觀、閱讀、用聽的、通知、關於。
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
                    favoritesSection
                    appearanceSection
                    readingSection
                    speechSection
                    notificationSection
                    aboutSection
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
            }
            .onChange(of: signals.count(.me)) { _, _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("me-top", anchor: .top) }
            }
        }
        .themedBackground()
        .rootChrome("我的")
        .onAppear { appIcon = AppIconChoice.current }
        // 查系統語音清單要一點時間，畫面出來後再查。
        .task { voiceName = speech.voiceQualityName }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewSheet()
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
                            FavoriteLine(entry: entry, divider: entry.id != recent.last?.id)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .cardSurface()
        }
    }

    // MARK: 設定

    private var appearanceSection: some View {
        @Bindable var store = themeStore
        return SettingsCard(title: "外觀") {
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
            .buttonStyle(.pressable)
            VStack(spacing: 0) {
                SettingsRow(icon: "circle.lefthalf.filled", title: "深淺色", divider: false) {
                    if !store.theme.supportsBoth { SettingsValue(text: "這套只有\(store.theme.light == nil ? "深色" : "淺色")") }
                }
                PillTabs(items: AppearanceMode.allCases.map { ($0, $0.title) }, selected: $store.appearance, fill: true, size: 34)
                    .padding(.horizontal, 14).padding(.bottom, 14)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(palette.lineSoft).frame(height: 1).padding(.leading, 56) }
            NavigationLink(value: Route.appIcon) {
                SettingsRow(icon: "app.badge", title: "App 圖示", chevron: true) {
                    Image(appIcon.previewName).resizable().frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    SettingsValue(text: appIcon.title)
                }
            }
            .buttonStyle(.pressable)
            VStack(spacing: 2) {
                SettingsRow(icon: "textformat.size", title: "內文字級", divider: false) {
                    Text("\(Int((store.fontScale * 100).rounded()))%")
                        .font(AppFont.mono(13.5, .semibold)).foregroundStyle(palette.text4)
                }
                Slider(value: $store.fontScale, in: 0.85...1.5, step: 0.05)
                    .tint(palette.accent)
                    .padding(.horizontal, 14).padding(.bottom, 12)
                    .accessibilityLabel("內文字級")
            }
        }
    }

    private var readingSection: some View {
        @Bindable var store = themeStore
        return SettingsCard(title: "閱讀", footer: "開著的時候，長按文章裡的字就能選取，再按「查詢」看系統內建的維基百科與辭典，也可以翻譯或拷貝。") {
            SettingsRow(icon: "character.cursor.ibeam", title: "文字可選取", divider: false) {
                Toggle("文字可選取", isOn: $store.selectableText).labelsHidden().tint(palette.accent)
            }
        }
    }

    private var speechSection: some View {
        @Bindable var speech = speech
        return SettingsCard(title: AppCopy.listen, footer: "文章、日報和精選都可以用聽的（耳機圖示）。想要更自然的聲音，到 iPhone 的「設定 → 輔助使用 → 語音內容 → 聲音 → 中文（台灣）」下載標示「優化」或「高品質」的語音，App 會自動改用。") {
            VStack(alignment: .leading, spacing: 10) {
                SettingsRow(icon: "speedometer", title: "語速", divider: false) {
                    if !voiceName.isEmpty { SettingsValue(text: "目前語音：\(voiceName)") }
                }
                PillTabs(items: SpeechText.rates.map { ($0.value, $0.label) }, selected: $speech.rate, fill: true, size: 34)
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
            .buttonStyle(.pressable)
        }
    }

    private var aboutSection: some View {
        SettingsCard(title: "關於") {
            NavigationLink(value: Route.widgets) {
                SettingsRow(icon: "square.grid.2x2", title: "小工具與 Siri", chevron: true)
            }
            .buttonStyle(.pressable)
            Button { showWhatsNew = true } label: {
                SettingsRow(icon: "sparkles", title: "這一版的新功能", chevron: true)
            }
            .buttonStyle(.pressable)
            Link(destination: AppConfig.apiBaseURL) {
                SettingsRow(icon: "globe", title: "\(AppCopy.siteName) 網站", chevron: true)
            }
            Link(destination: AppConfig.apiBaseURL.appendingPathComponent("privacy")) {
                SettingsRow(icon: "hand.raised", title: "隱私權說明", chevron: true)
            }
            Link(destination: AppConfig.apiBaseURL.appendingPathComponent("terms")) {
                SettingsRow(icon: "doc.text", title: "使用規則", chevron: true)
            }
            SettingsRow(icon: "info.circle", title: "版本", divider: false) {
                SettingsValue(text: AppConfig.versionText)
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
