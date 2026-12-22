import SwiftUI

/// 這一版的新功能。更新後第一次開啟會自動出現一次，之後可從「我的 → 關於」再看。
struct WhatsNewSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    /// 看過哪一版的介紹；與目前版本不同就再出現一次。
    static let seenKey = "whatsnew.seen"
    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private struct Feature: Identifiable {
        var icon: String
        var title: String
        var detail: String
        var id: String { title }
    }

    private static let features: [Feature] = [
        Feature(icon: "headphones", title: "播報", detail: "文章、日報和今日精選都能用聽的。鎖定畫面可以暫停、跳下一則，語速可調。"),
        Feature(icon: "rectangle.stack", title: "精選速覽", detail: "精選頁右上角進入，一張一張滑著看；按耳機可以邊聽邊自動翻頁。"),
        Feature(icon: "photo.on.rectangle", title: "分享圖卡", detail: "文章和日報都能出一張帶 QR Code 的圖卡，配色跟著你的主題。"),
        Feature(icon: "paintpalette", title: "30 套主題，還能自訂", detail: "多了 14 套新主題；也可以自己挑底色和強調色。"),
        Feature(icon: "chart.bar", title: "閱讀足跡", detail: "「我的」會記錄連續閱讀天數、最近七天讀了幾篇、最常讀的類別。"),
        Feature(icon: "hand.tap", title: "更順手", detail: "長按卡片可以收藏、標為已讀、分享或播報；長按 App 圖示可以直接開日報、熱點榜、搜尋和收藏。"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Kicker(text: "日耕 \(Self.currentVersion)")
                        Text("這一版的新功能")
                            .font(.system(size: 30, weight: .black)).tracking(-0.5).foregroundStyle(palette.text)
                    }
                    .padding(.top, 36)
                    ForEach(Self.features) { feature in
                        HStack(alignment: .top, spacing: 14) {
                            IconTile(systemName: feature.icon, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(feature.title).font(AppFont.ui(16, .bold)).foregroundStyle(palette.text)
                                Text(feature.detail).font(AppFont.ui(14)).lineSpacing(5).foregroundStyle(palette.text3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
            Button { dismiss() } label: {
                Text("開始使用").font(AppFont.ui(16, .semibold)).foregroundStyle(palette.accentContrast)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(palette.accent, in: Capsule())
            }
            .buttonStyle(CardPressStyle())
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
        }
        .background(palette.background.ignoresSafeArea())
        .onAppear { UserDefaults.standard.set(Self.currentVersion, forKey: Self.seenKey) }
    }
}
