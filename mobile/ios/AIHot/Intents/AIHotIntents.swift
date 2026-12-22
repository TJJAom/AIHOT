import AppIntents
import SwiftUI

// Siri 與「捷徑」App 用的兩個動作：唸出最新的幾則精選、唸出熱點榜前三名。
// 都不用打開 App；資料直接讀網站的公開 API。裝好 App 就能用，不需要先設定。

enum AIHotIntentError: Error, CustomLocalizedStringResourceConvertible {
    case unavailable

    var localizedStringResource: LocalizedStringResource {
        "目前連不上日耕，請稍後再試。"
    }
}

struct TopStoriesIntent: AppIntent {
    static var title: LocalizedStringResource = "今日精選"
    static var description = IntentDescription("唸出最新的三則精選標題。")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let page = try? await APIClient.shared.timeline(limit: 10), !page.cards.isEmpty else {
            throw AIHotIntentError.unavailable
        }
        let today = page.cards.filter { DateText.dayKey($0.anchorAt) == DateText.todayKey }
        let picked = Array((today.isEmpty ? page.cards : today).prefix(3))
        let heading = today.isEmpty ? "最新的精選" : "今天的精選"
        let rows = picked.enumerated().map { index, card in
            IntentRow(rank: index + 1, title: card.item.title,
                      detail: [Category.label(for: card.item.category), card.item.source.name].compactMap { $0 }.joined(separator: " · "))
        }
        return .result(dialog: IntentDialog(stringLiteral: SpeechText.list(opening: "\(heading)，", titles: picked.map(\.item.title))),
                       view: IntentListSnippet(heading: heading, rows: rows))
    }
}

struct HotRankingIntent: AppIntent {
    static var title: LocalizedStringResource = "熱點榜"
    static var description = IntentDescription("唸出過去 48 小時最熱的三個事件。")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let hot = try? await APIClient.shared.hot(), !hot.entries.isEmpty else {
            throw AIHotIntentError.unavailable
        }
        let picked = Array(hot.entries.prefix(3))
        let rows = picked.map { entry in
            IntentRow(rank: entry.rank, title: entry.story.title,
                      detail: "\(entry.sourceCount) 個來源 · 熱度 \(Int(entry.heat.rounded()))")
        }
        return .result(dialog: IntentDialog(stringLiteral: SpeechText.list(opening: "現在最熱的三件事，", titles: picked.map(\.story.title))),
                       view: IntentListSnippet(heading: "過去 \(hot.windowHours) 小時的熱點榜", rows: rows))
    }
}

struct AIHotShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TopStoriesIntent(),
                    phrases: [
                        "\(.applicationName)的今日精選",
                        "\(.applicationName)今天有什麼",
                        "用\(.applicationName)看今日精選",
                    ],
                    shortTitle: "今日精選",
                    systemImageName: "sparkles")
        AppShortcut(intent: HotRankingIntent(),
                    phrases: [
                        "\(.applicationName)的熱點榜",
                        "\(.applicationName)現在最熱的是什麼",
                        "用\(.applicationName)看熱點榜",
                    ],
                    shortTitle: "熱點榜",
                    systemImageName: "flame")
    }
}

// MARK: Siri 與捷徑裡顯示的小卡

private struct IntentRow: Identifiable {
    let rank: Int
    let title: String
    let detail: String
    var id: Int { rank }
}

/// 三則標題與來源。這裡沒有 App 的主題，用系統的文字顏色。
private struct IntentListSnippet: View {
    let heading: String
    let rows: [IntentRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(row.rank)")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.tint)
                        .frame(width: 16, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary).lineLimit(2)
                        Text(row.detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
