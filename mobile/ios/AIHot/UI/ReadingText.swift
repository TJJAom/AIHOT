import SwiftUI
import UIKit

// 讀長文字的地方（文章、事件、日報導讀）共用的一段文字。

/// 目前開著小卡的名詞，和點了一個名詞要做的事；由文章頁放進環境。
struct TermTap {
    var current: Int?
    var open: (Int) -> Void = { _ in }
}

private struct TermTapKey: EnvironmentKey {
    static let defaultValue = TermTap()
}

extension EnvironmentValues {
    var termTap: TermTap {
        get { self[TermTapKey.self] }
        set { self[TermTapKey.self] = newValue }
    }
}

/// 一段文字。帶名詞的字有點狀底線，點了開小卡；「我的 → 文字可選取」開著時可以長按選字。
struct ReadingText: View {
    @Environment(\.palette) private var palette
    @Environment(\.termTap) private var termTap
    @Environment(ThemeStore.self) private var themeStore

    private let runs: [InlineRun]
    private let size: CGFloat
    private let weight: UIFont.Weight
    private let lineSpacing: CGFloat
    private let tracking: CGFloat
    /// 不給就用主題的文字色。
    private let color: Color?

    init(_ runs: [InlineRun], size: CGFloat, weight: UIFont.Weight = .regular, lineSpacing: CGFloat = 0, tracking: CGFloat = 0, color: Color? = nil) {
        self.runs = runs
        self.size = size
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.tracking = tracking
        self.color = color
    }

    init(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, lineSpacing: CGFloat = 0, tracking: CGFloat = 0, color: Color? = nil) {
        self.init([InlineRun(text: text)], size: size, weight: weight, lineSpacing: lineSpacing, tracking: tracking, color: color)
    }

    var body: some View {
        if themeStore.selectableText {
            let text = selectable
            SelectableText(text: text, tint: UIColor(palette.accent), open: termTap.open)
                .fixedSize(horizontal: false, vertical: true)
                .alignmentGuide(.firstTextBaseline) { _ in Self.ascent(of: text) }
        } else {
            Text(plain)
                .lineSpacing(lineSpacing)
                .tracking(tracking)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.openURL, OpenURLAction { url in
                    guard let id = TermMarks.id(url) else { return .systemAction }
                    termTap.open(id)
                    return .handled
                })
        }
    }

    /// 第一行的基線離頂端多遠；UITextView 不會自己告訴 SwiftUI，和圖示、項目符號並排時要用。
    private static func ascent(of text: NSAttributedString) -> CGFloat {
        var ascent: CGFloat = 0
        _ = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text as CFAttributedString), &ascent, nil, nil)
        return ascent
    }

    private func font(_ run: InlineRun) -> UIFont {
        if run.code { return .monospacedSystemFont(ofSize: size * 0.88, weight: .regular) }
        let base = UIFont.systemFont(ofSize: size, weight: run.bold && weight.rawValue < UIFont.Weight.semibold.rawValue ? .semibold : weight)
        guard run.italic, let italic = base.fontDescriptor.withSymbolicTraits(.traitItalic) else { return base }
        return UIFont(descriptor: italic, size: size)
    }

    /// 給 SwiftUI 的 Text。
    private var plain: AttributedString {
        var out = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            piece.font = Font(font(run) as CTFont)
            piece.foregroundColor = run.link == nil ? color ?? palette.text : palette.link
            if let link = run.link {
                piece.link = link
                piece.underlineStyle = Text.LineStyle.single
            } else if let term = run.term {
                piece.link = TermMarks.url(term)
                piece.underlineStyle = Text.LineStyle(pattern: .dot, color: palette.accent)
                if term == termTap.current { piece.backgroundColor = palette.accentSoft }
            }
            out.append(piece)
        }
        return out
    }

    /// 給 UITextView。
    private var selectable: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakStrategy = .standard
        let out = NSMutableAttributedString()
        for run in runs {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font(run), .foregroundColor: UIColor(run.link == nil ? color ?? palette.text : palette.link), .paragraphStyle: paragraph,
            ]
            if tracking != 0 { attributes[.kern] = tracking }
            if let link = run.link {
                attributes[.link] = link
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            } else if let term = run.term {
                attributes[.link] = TermMarks.url(term)
                attributes[.underlineStyle] = NSUnderlineStyle([.single, .patternDot]).rawValue
                attributes[.underlineColor] = UIColor(palette.accent)
                if term == termTap.current { attributes[.backgroundColor] = UIColor(palette.accentSoft) }
            }
            out.append(NSAttributedString(string: run.text, attributes: attributes))
        }
        return out
    }
}

/// 可以長按選字的一段文字。選了一個詞，系統選單就有「查詢」（維基百科、辭典）、「翻譯」與「拷貝」。
/// 用 UITextView 是因為 SwiftUI 的 Text 在 iOS 26 以前只能整段拷貝，選不了一個詞。
private struct SelectableText: UIViewRepresentable {
    let text: NSAttributedString
    let tint: UIColor
    let open: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(open: open) }

    /// 不能編輯、不自己捲動、四邊不留白的 UITextView。
    private static func bareView() -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        return view
    }

    func makeUIView(context: Context) -> UITextView {
        let view = Self.bareView()
        // 連結照文字自己的顏色與底線，不套系統的藍色。
        view.linkTextAttributes = [:]
        // 長按名詞不要變成拖曳連結。
        view.textDragInteraction?.isEnabled = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.open = open
        view.tintColor = tint
        // 內容沒變就不重設，選到一半的字才不會不見。
        guard context.coordinator.text != text else { return }
        context.coordinator.text = text
        context.coordinator.tail = Self.tail(of: text)
        view.attributedText = text
    }

    private struct Style: Hashable { var font: UIFont?, lineSpacing: CGFloat }
    /// 量過的 `tail`：一篇文章有幾十段，字級與行距只有幾種。
    private static var tails: [Style: CGFloat] = [:]

    /// 最後一行下面多出來的行距：UITextView 會算進高度，SwiftUI 的 Text 不會。拿一個字量量看差多少。
    private static func tail(of text: NSAttributedString) -> CGFloat {
        guard text.length > 0 else { return 0 }
        var attributes = text.attributes(at: 0, effectiveRange: nil)
        let style = Style(font: attributes[.font] as? UIFont, lineSpacing: (attributes[.paragraphStyle] as? NSParagraphStyle)?.lineSpacing ?? 0)
        if let known = tails[style] { return known }
        let ruler = bareView()
        func height() -> CGFloat {
            ruler.attributedText = NSAttributedString(string: "國", attributes: attributes)
            return ruler.sizeThatFits(CGSize(width: 1000, height: 1000)).height
        }
        let spaced = height()
        attributes[.paragraphStyle] = nil
        let extra = max(0, spaced - height())
        tails[style] = extra
        return extra
    }

    /// 寬度照版面給的，高度照文字。寬度不限時（例如 HStack 在量每一格）回一行的大小。
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let limit = min(proposal.width ?? .infinity, 10_000)
        guard limit > 1 else { return .zero }
        let fitted = uiView.sizeThatFits(CGSize(width: limit, height: .greatestFiniteMagnitude))
        return CGSize(width: limit < 10_000 ? limit : fitted.width.rounded(.up), height: (fitted.height - context.coordinator.tail).rounded(.up))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var open: (Int) -> Void
        var text: NSAttributedString?
        var tail: CGFloat = 0

        init(open: @escaping (Int) -> Void) { self.open = open }

        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case let .link(url) = textItem.content, let id = TermMarks.id(url) else { return defaultAction }
            return UIAction { [open] _ in open(id) }
        }

        /// 名詞的網址只有 App 自己認得，長按不顯示「打開連結」的選單。
        func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            if case let .link(url) = textItem.content, TermMarks.id(url) != nil { return nil }
            return UITextItem.MenuConfiguration(menu: defaultMenu)
        }
    }
}
