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
        Feature(icon: "text.magnifyingglass", title: "看不懂的詞，點一下",
                detail: "文章裡有點狀底線的公司、術語和模型，點一下就有一句白話解釋，還有它在這篇裡的角色。"),
        Feature(icon: "book", title: "再點一下，看維基百科",
                detail: "小卡上的按鈕在 App 裡打開維基百科或官網，按「完成」就回到剛才那一行。"),
        Feature(icon: "doc.text.magnifyingglass", title: "站上還有誰提過它",
                detail: "小卡上的「站上幾篇」列出日耕所有提到它的文章。"),
        Feature(icon: "character.cursor.ibeam", title: "長按選字",
                detail: "長按文章裡的字就能選取，用系統的「查詢」「翻譯」或拷貝。不想要的話，到「我的 › 閱讀」關掉。"),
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
