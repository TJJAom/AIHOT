import SwiftUI

/// 每一版的重點；更新後第一次打開會跳出來一次，之後在「我的 → 關於」可以再看。
enum WhatsNew {
    struct Feature: Identifiable {
        var icon: String
        var title: String
        var detail: String
        var id: String { title }
    }

    static let features: [Feature] = [
        Feature(icon: "square.grid.2x2", title: "桌面小工具",
                detail: "主畫面和鎖定畫面可以放「今日精選」和「熱點榜」。長按主畫面空白處 › 編輯 › 加入小工具 › 日耕。"),
        Feature(icon: "mic", title: "Siri 與捷徑",
                detail: "對 Siri 說「日耕的今日精選」或「日耕的熱點榜」，不用打開 App 就看得到、聽得到。"),
        Feature(icon: "paintpalette", title: "主題 38 套，深淺色分開選",
                detail: "多了 10 套新配色，有些有自己的背景、卡片會發光。深淺色可以單獨切換，不必跟著主題。"),
        Feature(icon: "rectangle.on.rectangle", title: "卡片重新設計",
                detail: "每個分類有自己的顏色，AI 評分變成小圓環，「全部」也看得出哪些是精選。"),
        Feature(icon: "arrow.right.circle", title: "接著讀",
                detail: "文章最下面直接接下一篇，不用退回列表。右上角「…」可以調字級和深淺色。"),
        Feature(icon: "checkmark.circle", title: "整天標為已讀",
                detail: "日期列右邊的「…」。同一件事有好幾家報導時，讀過一篇就全部算已讀。"),
    ]

    /// 看過哪一版的介紹；記在裝置上，看過就不再自動跳出來。
    private static let seenKey = "whatsnew.seen"
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
    static var isUnseen: Bool { UserDefaults.standard.string(forKey: seenKey) != version }
    static func markSeen() { UserDefaults.standard.set(version, forKey: seenKey) }
}

struct WhatsNewSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Kicker(text: "\(AppCopy.name) \(WhatsNew.version)")
                        Text("這一版的新功能")
                            .font(.system(size: 30, weight: .black)).tracking(-0.5).foregroundStyle(palette.text)
                    }
                    .padding(.top, 36)
                    ForEach(WhatsNew.features) { feature in
                        HStack(alignment: .top, spacing: 14) {
                            IconTile(systemName: feature.icon, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(feature.title).font(AppFont.ui(16, .bold)).foregroundStyle(palette.text)
                                Text(feature.detail).font(AppFont.ui(14)).lineSpacing(5).foregroundStyle(palette.text3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
            Button { dismiss() } label: {
                Text("開始使用").font(AppFont.ui(16, .semibold)).foregroundStyle(palette.accentContrast)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(palette.accent, in: Capsule())
            }
            .buttonStyle(.pressable)
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
        }
        .background(palette.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .sheetChrome()
        .onAppear { WhatsNew.markSeen() }
    }
}
