#if DEBUG
import SwiftUI
import UIKit

/// 只在 Debug 建置存在（Release 整個檔案不編進去）：用啟動參數直接開到指定畫面、塞示範資料，
/// 方便沒有模擬器視窗、點不了畫面時截圖驗收。
///
///     xcrun simctl launch --terminate-running-process booted com.dayacre.aihot \
///         -debug.screen themes -theme.id aurora -debug.seed YES -debug.speech YES
///
/// - `-debug.screen <名稱>`：見下面的 case（item／story／topic 可用 `-debug.id` 指定；不給就取目前站上的第一筆；term 是名詞的文章清單，要給名詞編號）。
/// - `-debug.scroll <點數>`：等資料載入後（約 6 秒）把頁面往下捲這麼多點，截長頁面的下半段；超過底部就停在底部。
/// - `-debug.index <n>`：速覽（deck）從第幾張開始，0 是第一張。
/// - `-debug.term <n>`：文章（item）載入後直接打開第幾個名詞的小卡，0 是第一個。
/// - `-text.selectable NO`：關掉「文字可選取」，看另一種畫法。
/// - `-theme.id <主題 id>`、`-theme.appearance system|light|dark`：UserDefaults 的啟動參數會蓋過已存的設定。
///   自訂主題用 `-theme.id custom`，搭配 `-theme.custom.accent <十進位色碼>`、`-theme.custom.base black`、`-theme.custom.glow YES`。
/// - `-debug.seed YES`：塞示範的閱讀足跡與收藏（收藏取精選前四則，需要網路）。
/// - `-debug.speech YES`：載入一份暫停中的示範播報佇列，任何畫面都看得到迷你播放列。
/// - `-debug.speak YES`：真的把示範佇列唸一遍（會出聲），每一小段在標準輸出印一行 `[speech] …`，
///   唸完印 `[speech] finished all`；用 `xcrun simctl launch --console-pty` 可以看到。
enum DebugScreen: String, Identifiable {
    case featured, deck, all, search, daily, topics, me, themes, favorites, notifications, widgets, hot
    case item, story, topic, term
    case whatsNew = "whatsnew"
    case nowPlaying = "nowplaying"
    case shareItem = "shareitem"
    case shareReport = "sharereport"
    /// 文章裡的「字級與外觀」。
    case reading

    var id: String { rawValue }

    static var requested: DebugScreen? {
        UserDefaults.standard.string(forKey: "debug.screen").flatMap(DebugScreen.init(rawValue:))
    }
    static var wantsSeed: Bool { UserDefaults.standard.bool(forKey: "debug.seed") }
    static var wantsSpeech: Bool { UserDefaults.standard.bool(forKey: "debug.speech") || requested == .nowPlaying }
    static var wantsSpeak: Bool { UserDefaults.standard.bool(forKey: "debug.speak") }
    static var index: Int { UserDefaults.standard.integer(forKey: "debug.index") }
    static var termIndex: Int? { UserDefaults.standard.string(forKey: "debug.term").flatMap(Int.init) }

    /// `-debug.scroll`：頁面本體就是畫面上最大的那個可以直向捲動的區域，把它往下捲。
    @MainActor
    static func applyScroll() async {
        let distance = UserDefaults.standard.double(forKey: "debug.scroll")
        guard distance > 0 else { return }
        try? await Task.sleep(for: .seconds(6))
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) else { return }
        let page = visibleScrollViews(in: window)
            .filter { $0.contentSize.height > $0.bounds.height }
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
        guard let page else { return }
        let end = max(0, page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height)
        page.setContentOffset(CGPoint(x: 0, y: min(CGFloat(distance), end)), animated: false)
    }

    @MainActor
    private static func visibleScrollViews(in view: UIView) -> [UIScrollView] {
        if view.isHidden || view.alpha == 0 { return [] }
        let own = (view as? UIScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap { visibleScrollViews(in: $0) }
    }

    /// 以 sheet 呈現的畫面。
    @ViewBuilder
    static func sheet(_ screen: DebugScreen) -> some View {
        switch screen {
        case .shareItem: ShareCardSheet(content: sampleItemCard)
        case .shareReport: ShareCardSheet(content: sampleReportCard)
        case .reading: ReadingSettingsSheet()
        default: NowPlayingSheet().presentationDetents([.large])
        }
    }

    static let sampleItemCard = ShareCardContent(
        kicker: "AI 導讀", dateText: "12月22日 星期二",
        title: "OpenAI 宣布新一代推理模型，長時間自主工作能力大幅提升",
        summary: "新模型能連續處理數小時的多步驟任務，並在過程中自行檢查結果。官方同時公布了價格與開放時程，企業用戶本週起可以申請試用。",
        points: [], source: "OpenAI News", score: 88,
        url: URL(string: "https://aihot.dayacre.com/items/sample")!)

    static let sampleReportCard = ShareCardContent(
        kicker: "本期頭條", dateText: "12月22日 星期二",
        title: "三大實驗室同週發表新模型，推理能力成為主戰場", summary: nil,
        points: ["Anthropic 公布代理人安全評測框架，並開放外部研究者申請",
                 "歐盟 AI 法實施細則定案，通用模型供應商有六個月緩衝期",
                 "開源社群釋出可在手機上執行的多模態小模型"],
        source: "AI 日報 · 第 48 期", score: nil,
        url: URL(string: "https://aihot.dayacre.com/daily/2026-12-22")!)

    static let sampleSpeechItems: [SpeechItem] = [
        SpeechItem(id: "s1", title: "OpenAI 宣布新一代推理模型，長時間自主工作能力大幅提升", subtitle: "OpenAI News",
                   chunks: ["OpenAI 宣布新一代推理模型。", "新模型能連續處理數小時的多步驟任務。"], itemID: "sample"),
        SpeechItem(id: "s2", title: "Anthropic 公布代理人安全評測框架", subtitle: "Anthropic",
                   chunks: ["Anthropic 公布代理人安全評測框架。", "並開放外部研究者申請。", "評測涵蓋長時間任務。"], itemID: "sample"),
        SpeechItem(id: "s3", title: "歐盟 AI 法實施細則定案", subtitle: "The Decoder", chunks: ["歐盟 AI 法實施細則定案。"], itemID: nil),
        SpeechItem(id: "s4", title: "開源社群釋出可在手機上執行的多模態小模型", subtitle: "Hugging Face", chunks: ["開源社群釋出小模型。"], itemID: nil),
    ]
}

extension ReadStore {
    /// 示範用的閱讀足跡：最近七天每天幾篇、累計與類別。
    func debugSeed() {
        let today = DateText.todayKey
        let counts = [2, 0, 5, 3, 1, 4, 2]
        var days: [String: Int] = [:]
        for (offset, count) in counts.reversed().enumerated() where count > 0 {
            days[DateText.addDays(today, -offset)] = count
        }
        debugReplace(daily: days, total: 86, categories: ["ai-models": 31, "industry": 22, "ai-products": 14, "paper": 9])
    }
}
#endif
