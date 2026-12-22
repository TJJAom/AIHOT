import SwiftUI
import UIKit

// MARK: 字體（對應網頁版的像素值）

enum AppFont {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .monospaced) }
    /// 大數字：圓體、等寬數字。
    static func figure(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded).monospacedDigit() }
}

// MARK: 小元件

/// 來源頭像：有圖用圖，否則以首字母做單色章。
struct SourceAvatar: View {
    @Environment(\.palette) private var palette
    let name: String
    var iconUrl: String? = nil
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().fill(palette.accentSoft)
            if let url = APIClient.shared.resolveMedia(iconUrl) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: { monogram }
                .clipShape(Circle())
            } else { monogram }
        }
        .frame(width: size, height: size)
    }

    private var monogram: some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
            .font(.system(size: size * 0.55, weight: .bold))
            .foregroundStyle(palette.accent)
    }
}

/// AI 評分環：一圈弧線表示 0–100，中間是分數（85+ 暖紅、70+ 強調色、其餘灰）。
struct ScoreRing: View {
    @Environment(\.palette) private var palette
    let score: Int?
    var size: CGFloat = 30
    /// 大的環在分數下面多寫「AI 評分」，出現時弧線從零畫到分數（速覽用）；列表上的小環不動。
    var labeled = false
    @State private var shown = false

    var body: some View {
        if let score {
            let tone: Color = score >= 85 ? palette.hot : score >= 70 ? palette.accent : palette.text4
            let fraction = CGFloat(min(100, max(0, score))) / 100
            let width = size * 0.085
            ZStack {
                Circle().stroke(tone.opacity(0.16), lineWidth: width)
                Circle()
                    .trim(from: 0, to: labeled && !shown ? 0 : fraction)
                    .stroke(tone, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(score)").font(AppFont.figure(size * 0.37)).foregroundStyle(tone)
                    if labeled {
                        Text("AI 評分").font(.system(size: size * 0.13, weight: .medium)).foregroundStyle(palette.text4)
                    }
                }
            }
            .frame(width: size, height: size)
            .onAppear { if labeled { withAnimation(.easeOut(duration: 0.7)) { shown = true } } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("AI 評分 \(score)")
        }
    }
}

enum BadgeTone { case selected, accent, neutral, hot }

struct Badge: View {
    @Environment(\.palette) private var palette
    let text: String
    var tone: BadgeTone = .neutral
    var dot = false

    var body: some View {
        let (fg, bg): (Color, Color) = switch tone {
        case .selected: (palette.amber, palette.amberSoft)
        case .accent: (palette.accent, palette.accentSoft)
        case .hot: (palette.hot, palette.hotSoft)
        case .neutral: (palette.text3, palette.sunk)
        }
        HStack(spacing: 4) {
            if dot { Circle().fill(fg).frame(width: 5, height: 5) }
            Text(text).font(AppFont.ui(11, .medium))
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8).frame(height: 18)
        .background(bg, in: Capsule())
        .overlay(tone == .neutral ? Capsule().strokeBorder(palette.lineSoft, lineWidth: 1) : nil)
    }
}

/// 分類小標：色點加分類名，顏色照分類（單色主題用強調色）。
struct CategoryChip: View {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style
    let key: String?

    var body: some View {
        if let label = Category.label(for: key) {
            let tint = Category.tint(for: key, palette, monochrome: style.monochrome)
            HStack(spacing: 4) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(label).font(AppFont.ui(11.5, .semibold)).foregroundStyle(tint)
            }
            .padding(.leading, 6).padding(.trailing, 8).frame(height: 20)
            .background(tint.opacity(palette.isDark ? 0.16 : 0.1), in: Capsule())
        }
    }
}

/// 「只看未讀」這類可疊加的篩選：帶勾選圈的藥丸。
struct ToggleChip: View {
    @Environment(\.palette) private var palette
    let title: String
    @Binding var on: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { on.toggle() }
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle().strokeBorder(on ? palette.accent : palette.lineStrong, lineWidth: 1)
                    if on {
                        Circle().fill(palette.accent)
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.accentContrast)
                    }
                }
                .frame(width: 16, height: 16)
                Text(title).font(AppFont.ui(13, .medium))
            }
            .foregroundStyle(on ? palette.accent : palette.text2)
            .padding(.leading, 8).padding(.trailing, 14).frame(height: 32)
            .background(on ? palette.accentSoft : palette.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(on ? palette.accent.opacity(0.35) : palette.lineStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 一組互斥的藥丸分頁（網頁版 PillTabs）：灰底槽，選中者白底；深色主題的卡片色和槽幾乎一樣，改用一層淡亮色。
struct PillTabs<Key: Hashable>: View {
    @Environment(\.palette) private var palette
    @Namespace private var cells
    let items: [(key: Key, label: String)]
    @Binding var selected: Key
    var fill = false
    var size: CGFloat = 32

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                let on = item.key == selected
                Button {
                    withAnimation(.spring(duration: 0.3)) { selected = item.key }
                } label: {
                    Text(item.label)
                        .font(AppFont.ui(13.5, on ? .semibold : .medium))
                        .foregroundStyle(on ? palette.text : palette.text3)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: fill ? .infinity : nil)
                        .frame(height: size - 6)
                        .matchedGeometryEffect(id: item.key, in: cells)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background {
            // 選中的底色整列只有一個，跟著選中那一格的位置滑過去；放在整列後面，經過時不會蓋住別格的字。
            if items.contains(where: { $0.key == selected }) {
                Capsule().fill(palette.isDark ? palette.text.opacity(0.16) : palette.surface)
                    .shadow(color: .black.opacity(palette.isDark ? 0 : 0.06), radius: 2, y: 1)
                    .matchedGeometryEffect(id: selected, in: cells, isSource: false)
            }
        }
        .padding(3)
        .background(palette.sunk, in: Capsule())
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// 短橫線加小字的段落眉標（網頁版 Kicker）。
struct Kicker: View {
    @Environment(\.palette) private var palette
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(palette.accent).frame(width: 18, height: 2)
            Text(text).font(AppFont.ui(12, .semibold)).tracking(3).foregroundStyle(palette.accent)
        }
    }
}

/// 來源一行：「The Decoder · 04:37」
struct SourceLine: View {
    @Environment(\.palette) private var palette
    let source: String
    var at: String? = nil
    var relative = false

    var body: some View {
        HStack(spacing: 6) {
            Text(source).lineLimit(1)
            if let at, !at.isEmpty {
                Text("·")
                Text(relative ? DateText.relative(at) : DateText.time(at)).font(AppFont.mono(12, .regular))
            }
        }
        .font(AppFont.ui(12.5))
        .foregroundStyle(palette.text4)
    }
}

/// 分頁頂欄右側的圓形圖示鈕；active 時以強調色填滿。
struct HeaderIconButton: View {
    @Environment(\.palette) private var palette
    let systemName: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? palette.accentContrast : palette.text2)
                .frame(width: 34, height: 34)
                .background(active ? palette.accent : palette.sunk, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: 按壓與捲動

/// 卡片類連結的按壓回饋：按下時略縮、略暗，放開彈回。不改版面大小。
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

/// 卡片捲進、捲出畫面時淡入淡出並略縮；開了「減少動態效果」就不做。
struct ScrollFade: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            // 只在卡片剛露出四分之一時作用，露出來之後就是完整的樣子，不影響閱讀。
            content.scrollTransition(.interactive.threshold(.visible(0.25))) { view, phase in
                view
                    .opacity(phase.isIdentity ? 1 : 0.4)
                    .scaleEffect(phase.isIdentity ? 1 : 0.97)
            }
        }
    }
}

extension View {
    func scrollFade() -> some View { modifier(ScrollFade()) }
}

// MARK: 日期列與時間軸

/// 日期列：「11月4日 ⌄ 星期三 · 11 條 …… 只看未讀」，貼頂、底色 daybar。
struct DayHeader<Aside: View>: View {
    @Environment(\.palette) private var palette
    let day: String
    let count: Int?
    var collapsed: Bool = false
    var onToggle: (() -> Void)? = nil
    /// 有給就在右邊多一個選單：這一天全部標為已讀。
    var onMarkRead: (() -> Void)? = nil
    @ViewBuilder var aside: () -> Aside

    var body: some View {
        let today = DateText.todayKey
        HStack(spacing: 8) {
            // 不能收合時只放文字：停用的按鈕會被系統淡化，看起來像失效。
            if let onToggle {
                Button(action: onToggle) { label(today) }.buttonStyle(.plain)
            } else {
                label(today)
            }
            Spacer(minLength: 0)
            aside()
            if let onMarkRead {
                Menu {
                    Button { onMarkRead() } label: { Label("這一天全部標為已讀", systemImage: "checkmark.circle") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.text4)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, -10)
                .accessibilityLabel("這一天的更多操作")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(palette.daybar)
    }

    private func label(_ today: String) -> some View {
        HStack(spacing: 8) {
            Text(day == today ? "今天" : DateText.monthDay(day, today: today))
                .font(AppFont.ui(17, .bold)).foregroundStyle(palette.text)
            if onToggle != nil {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.text4)
                    .rotationEffect(.degrees(collapsed ? -90 : 0))
            }
            HStack(spacing: 0) {
                if day == today { Text(DateText.monthDay(day, today: today) + " ") }
                Text(DateText.weekdayShort(day))
                if let count { Text(" · \(count) 條") }
            }
            .font(AppFont.ui(12.5)).foregroundStyle(palette.text4).lineLimit(1)
        }
    }
}

/// 一格時間軸：左側時間、中間軸線與節點、右側內容。軸線貫穿整格，讓一天讀成一條線。
struct TimelineSlot<Content: View>: View {
    @Environment(\.palette) private var palette
    let at: String
    var isFirst = false
    var isLast = false
    /// 節點的顏色；不給就用強調色。列表用分類色，一眼看得出這一天各類的分布。
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content

    private let dotY: CGFloat = 25

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(DateText.time(at))
                .font(AppFont.mono(12.5))
                .foregroundStyle(palette.text3)
                .frame(width: 46, alignment: .leading)
                .padding(.top, dotY - 8)
            ZStack(alignment: .top) {
                // 軸線：第一格從節點開始，最後一格到節點為止，中間貫穿整格（含下方間距）。
                GeometryReader { geo in
                    let top: CGFloat = isFirst ? dotY : 0
                    let bottom: CGFloat = isLast ? dotY : geo.size.height + 12
                    Rectangle()
                        .fill(palette.lineStrong)
                        .frame(width: 1, height: max(0, bottom - top))
                        .offset(y: top)
                        .frame(maxWidth: .infinity)
                }
                Circle()
                    .fill(palette.background)
                    .frame(width: 15, height: 15)
                    .overlay(Circle().fill(tint ?? palette.accent).frame(width: 7, height: 7))
                    .padding(.top, dotY - 7.5)
            }
            .frame(width: 18)
            content()
                .padding(.leading, 8)
        }
        .padding(.bottom, 12)
    }
}

// MARK: 狀態

struct ErrorStateView: View {
    @Environment(\.palette) private var palette
    let error: Error
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(palette.hot)
                .frame(width: 64, height: 64)
                .background(palette.hotSoft, in: Circle())
            Text(error.localizedDescription)
                .font(AppFont.ui(15)).multilineTextAlignment(.center).foregroundStyle(palette.text3)
            Button {
                Task { await retry() }
            } label: {
                Text("重試")
                    .font(AppFont.ui(15, .semibold))
                    .foregroundStyle(palette.accentContrast)
                    .padding(.horizontal, 28).frame(height: 44)
                    .background(palette.accent, in: Capsule())
            }
            .buttonStyle(.pressable)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct EmptyStateView: View {
    @Environment(\.palette) private var palette
    let icon: String
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(palette.accent)
                .frame(width: 64, height: 64)
                .background(palette.accentSoft, in: Circle())
                .padding(.bottom, 4)
            Text(title).font(AppFont.ui(17, .semibold)).foregroundStyle(palette.text).multilineTextAlignment(.center)
            if let detail {
                Text(detail).font(AppFont.ui(14)).lineSpacing(3).foregroundStyle(palette.text3).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

enum LoadState<T> {
    case idle, loading, loaded(T), failed(Error)
    var value: T? { if case let .loaded(v) = self { v } else { nil } }
    var isLoading: Bool { if case .loading = self { true } else { false } }
}

/// 載入中的假卡片：跟真的卡片同樣的版面，資料到了不會跳動；一道亮帶由左掃到右。開了「減少動態效果」就不掃。
struct FeedSkeleton: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var count = 4
    /// 精選與全部的列表左邊有時間軸；其他頁沒有。
    var timeline = true
    @State private var phase: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(0..<count, id: \.self) { i in
                HStack(alignment: .top, spacing: 8) {
                    if timeline {
                        bar(width: 34, height: 10).padding(.top, 20).frame(width: 64, alignment: .leading)
                    }
                    card(short: i % 2 == 1)
                }
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("載入中")
    }

    private func card(short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                bar(width: 52, height: 18)
                bar(width: 70, height: 10)
                Spacer()
                Circle().fill(palette.sunk).frame(width: 30, height: 30)
            }
            bar(width: nil, height: 16)
            bar(width: short ? 150 : 190, height: 16)
            bar(width: nil, height: 11).padding(.top, 2)
            bar(width: 170, height: 11)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { sweep }
        .cardSurface()
    }

    /// 亮帶用卡片自己的底色：掃過灰塊時才看得出來，卡片留白處不受影響。
    private var sweep: some View {
        GeometryReader { geo in
            LinearGradient(colors: [palette.surface.opacity(0), palette.surface.opacity(0.75), palette.surface.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.45)
                .offset(x: (phase * 1.6 - 0.5) * geo.size.width)
        }
        .clipped()
        .allowsHitTesting(false)
    }

    private func bar(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(palette.sunk)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

// MARK: 頁面底色

private struct InsideRootChromeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 分頁根頁面已經由 RootChrome 畫了整頁背景，裡面的內容不用再畫一次。
    var insideRootChrome: Bool {
        get { self[InsideRootChromeKey.self] }
        set { self[InsideRootChromeKey.self] = newValue }
    }
}

struct ThemedBackground: ViewModifier {
    @Environment(\.palette) private var palette
    @Environment(\.insideRootChrome) private var insideRootChrome

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { if !insideRootChrome { ThemeBackdrop() } }
            .toolbarBackground(palette.background, for: .navigationBar)
    }
}

/// 彈出的頁面（目錄、字級、圖卡…）跟著目前主題的深淺色，不跟系統；不然淺色主題在深色系統下，標題列會是白字。
private struct SheetChrome: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(palette.isDark ? .dark : .light)
            .tint(palette.accent)
    }
}

extension View {
    func themedBackground() -> some View { modifier(ThemedBackground()) }
    func sheetChrome() -> some View { modifier(SheetChrome()) }

    func openExternal(_ url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        UIApplication.shared.open(url)
    }
}

struct ShareButton: View {
    let url: URL
    var body: some View {
        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
            .accessibilityLabel("分享連結")
    }
}

/// 自動換行佈局（標籤雲、快訊、文章的來源行）。單獨一項就比整行寬的，限制在一行的寬度內，由它自己截斷。
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let slots = arrange(subviews, width: width)
        let right = slots.reduce(0) { max($0, $1.x + $1.size.width) }
        let bottom = slots.reduce(0) { max($0, $1.y + $1.size.height) }
        return CGSize(width: width == .infinity ? right : width, height: bottom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, slot) in zip(subviews, arrange(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + slot.x, y: bounds.minY + slot.y), proposal: slot.proposal)
        }
    }

    private struct Slot { var x: CGFloat; var y: CGFloat; var size: CGSize; var proposal: ProposedViewSize }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Slot] {
        var out: [Slot] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            var proposal = ProposedViewSize.unspecified
            var size = subview.sizeThatFits(proposal)
            if size.width > width {
                proposal = ProposedViewSize(width: width, height: nil)
                size = subview.sizeThatFits(proposal)
            }
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            out.append(Slot(x: x, y: y, size: size, proposal: proposal))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return out
    }
}

// MARK: 分頁頂欄

/// 分頁根頁面的單行頂欄（網頁手機版 PhoneBar）。系統導覽列在這些頁面隱藏：
/// iOS 26 起根頁面的導覽列即使設成 inline，仍會在分類列上方保留大標題區，造成不必要的留白。
/// 標題右邊可以帶一行小字（日期之類），最右邊可以放一兩個小工具。
struct RootHeader<Trailing: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(AppFont.ui(22, .heavy)).foregroundStyle(palette.text)
                if let subtitle {
                    Text(subtitle).font(AppFont.ui(12.5)).foregroundStyle(palette.text4).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            // 螢幕窄的時候先縮小字，不擠壓右邊的工具。
            trailing().layoutPriority(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .frame(maxWidth: .infinity)
    }
}

/// 分頁根頁面：隱藏系統導覽列、頂部放單行頂欄。推進去的子頁面仍有系統返回列。
/// 頂欄與捲動區上下排列，不用 safeAreaInset：下拉重整的系統控制項搭配 safeAreaInset 時，
/// 收回後偶爾留下一大段空白卡住（11/5 實機回報）。
struct RootChrome<Trailing: View>: ViewModifier {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            RootHeader(title: title, subtitle: subtitle, trailing: trailing)
            content
                .frame(maxHeight: .infinity)
                .environment(\.insideRootChrome, true)
        }
        .background(ThemeBackdrop())
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension View {
    func rootChrome(_ title: String, subtitle: String? = nil) -> some View {
        modifier(RootChrome(title: title, subtitle: subtitle) { EmptyView() })
    }

    /// 頂欄右側帶按鈕的版本。
    func rootChrome<Trailing: View>(_ title: String, subtitle: String? = nil,
                                    @ViewBuilder trailing: @escaping () -> Trailing) -> some View {
        modifier(RootChrome(title: title, subtitle: subtitle, trailing: trailing))
    }

    /// 各分頁共用的下拉重整，直接掛在 ScrollView 上。
    /// 指示器由 App 自己畫：系統轉圈在這些頁面上看不到（11/5 實機與模擬器都只有一段空白），
    /// 所以系統的轉圈設為透明，改用強調色的箭頭（下拉中，拉夠會轉向並輕觸）與轉圈（重整中）。
    /// 工作放進獨立 Task：重整中畫面更新會取消 refreshable 自己的工作，指示器就收不回來。
    func pullToRefresh(_ action: @escaping @MainActor () async -> Void) -> some View {
        modifier(PullToRefresh(action: action))
    }
}

private struct PullToRefresh: ViewModifier {
    @Environment(\.palette) private var palette
    let action: @MainActor () async -> Void
    @State private var pull: CGFloat = 0
    @State private var refreshing = false
    @State private var finished = 0

    /// 系統觸發重整的距離約 70pt；箭頭在此轉向。
    private static let armAt: CGFloat = 70
    private var armed: Bool { pull >= Self.armAt }

    func body(content: Content) -> some View {
        content
            .trackingPull($pull)
            .refreshable {
                refreshing = true
                await Task { @MainActor in await action() }.value
                withAnimation(.easeOut(duration: 0.2)) { refreshing = false }
                finished += 1
            }
            .overlay(alignment: .top) { indicator }
            .sensoryFeedback(.impact(weight: .light), trigger: armed) { _, now in now && !refreshing }
            .sensoryFeedback(.success, trigger: finished)
            .onAppear { UIRefreshControl.appearance().tintColor = .clear }
    }

    @ViewBuilder private var indicator: some View {
        let visible = refreshing || pull > 6
        ZStack {
            if refreshing {
                ProgressView().controlSize(.regular).tint(palette.accent)
            } else {
                Image(systemName: "arrow.down")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(palette.accent)
                    .rotationEffect(.degrees(armed ? 180 : 0))
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: armed)
            }
        }
        .frame(width: 34, height: 34)
        .background(Circle().fill(palette.surface).shadow(color: .black.opacity(0.12), radius: 4, y: 1))
        .overlay(Circle().stroke(palette.line, lineWidth: 0.5))
        .scaleEffect(refreshing ? 1 : min(1, max(0.4, pull / Self.armAt)))
        .opacity(visible ? 1 : 0)
        // 跟著手指往下，最多停在 18pt；重整中固定在頂端那段空白的中間。
        .offset(y: refreshing ? 14 : min(18, max(0, pull - 40)))
        .animation(.easeOut(duration: 0.15), value: refreshing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private extension View {
    /// 下拉距離（內容頂端被拉下多少 pt）；iOS 17 沒有捲動幾何 API，只在重整時顯示轉圈。
    @ViewBuilder func trackingPull(_ pull: Binding<CGFloat>) -> some View {
        if #available(iOS 18, *) {
            onScrollGeometryChange(for: CGFloat.self) { max(0, -($0.contentOffset.y + $0.contentInsets.top)) } action: { _, value in
                pull.wrappedValue = value
            }
        } else {
            self
        }
    }
}

/// 搜尋框藥丸（全部動態）。focusTrigger 每變一次就把游標放進來（主畫面捷徑「搜尋」用）。
struct SearchField: View {
    @Environment(\.palette) private var palette
    @Binding var text: String
    var prompt = "搜尋標題、摘要…"
    var focusTrigger = 0
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool
    @State private var seenTrigger = 0

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(palette.text4)
            TextField(prompt, text: $text)
                .font(AppFont.ui(15))
                .foregroundStyle(palette.text)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = ""; focused = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(palette.text4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜尋")
            }
        }
        .padding(.horizontal, 14).frame(height: 38)
        .background(palette.sunk, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.lineSoft, lineWidth: 1))
        .onChange(of: focusTrigger, initial: true) { _, new in
            guard new != seenTrigger else { return }
            seenTrigger = new
            // 剛切到這個分頁時輸入框還沒準備好，稍等一下再給焦點。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }
}
