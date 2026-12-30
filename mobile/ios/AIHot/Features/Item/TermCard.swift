import SwiftUI

/// 名詞小卡：一句白話解釋、它在這篇裡的角色，再往下是維基百科或官網，和站上提過它的文章。
/// 畫在文章頁的底部，不用系統的 sheet：開著的時候照樣能捲文章、點下一個名詞或進別的頁面。
struct TermCard: View {
    @Environment(\.palette) private var palette
    @AccessibilityFocusState private var focused: Bool
    let term: ArticleTerm
    let openPage: (WebLink) -> Void
    let close: () -> Void
    @State private var drag: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(palette.lineStrong).frame(width: 36, height: 5)
                .frame(maxWidth: .infinity).padding(.top, 8)
                .accessibilityHidden(true)
            title.padding(.top, 6)
            Text(term.gloss)
                .font(AppFont.ui(16.5)).lineSpacing(6).foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if !term.note.isEmpty { note.padding(.top, 14) }
            actions.padding(.top, 16)
            Text("解釋由 AI 依公開資料撰寫，可能有誤")
                .font(AppFont.ui(11.5)).foregroundStyle(palette.text4)
                .padding(.top, 10)
        }
        .padding(.horizontal, 18).padding(.bottom, 14)
        .frame(maxWidth: 560)
        .cardSurface(radius: 22)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface)
            .shadow(color: .black.opacity(palette.isDark ? 0.5 : 0.16), radius: 20, y: 6))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .offset(y: max(0, drag))
        .gesture(dismissDrag)
        .sensoryFeedback(.selection, trigger: term.id)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, close)
        .onAppear { focused = true }
        .onChange(of: term.id) { _, _ in focused = true }
    }

    private var title: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 8) {
                    Text(term.surface)
                        .font(AppFont.ui(20, .bold)).foregroundStyle(palette.text)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($focused)
                    Badge(text: term.kindLabel, tone: .accent).fixedSize()
                }
                if term.name.caseInsensitiveCompare(term.surface) != .orderedSame {
                    Text(term.name).font(AppFont.ui(13)).foregroundStyle(palette.text4)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(palette.text3)
                    .frame(width: 30, height: 30).background(palette.sunk, in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -8)
            .accessibilityLabel("關閉")
        }
    }

    private var note: some View {
        var lead = AttributedString("這篇裡")
        lead.font = AppFont.ui(14.5, .semibold)
        lead.foregroundColor = palette.accent
        return Text(lead + AttributedString("　\(term.note)"))
            .font(AppFont.ui(14.5)).lineSpacing(5).foregroundStyle(palette.text2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if let link = term.link.flatMap({ WebLink($0.url) }) ?? WebLink.search("\(term.surface) AI") {
                Button { openPage(link) } label: {
                    // 條目名稱放不下就不寫，不要截成看不懂的幾個字。
                    ViewThatFits(in: .horizontal) {
                        linkLabel(detail: term.link?.detail)
                        linkLabel(detail: nil)
                    }
                    .font(AppFont.ui(14.5, .semibold)).lineLimit(1)
                    .foregroundStyle(palette.accentContrast)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(palette.accent, in: Capsule())
                }
                .buttonStyle(.pressable)
            }
            if term.articles > 1 {
                NavigationLink(value: Route.term(id: term.id, name: term.surface)) {
                    HStack(spacing: 4) {
                        Text("站上 \(term.articles) 篇")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    }
                    .font(AppFont.ui(14.5, .medium)).lineLimit(1).fixedSize()
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 14).frame(height: 44)
                    .background(palette.sunk, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func linkLabel(detail: String?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: term.link == nil ? "magnifyingglass" : term.link?.type == "wiki" ? "book" : "globe")
                .font(.system(size: 13, weight: .semibold))
            Text(term.link?.label ?? "上網搜尋")
            if let detail { Text(detail).fontWeight(.regular).opacity(0.8) }
        }
    }

    /// 往下撥就關掉；撥得不夠就彈回來。
    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                if value.translation.height > 70 || value.predictedEndTranslation.height > 180 {
                    close()
                } else {
                    withAnimation(.spring(duration: 0.3)) { drag = 0 }
                }
            }
    }
}
