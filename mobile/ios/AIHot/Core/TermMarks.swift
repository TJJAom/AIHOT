import Foundation

/// 把文章的名詞標到文字上。每個詞只標第一次出現的地方：先找 AI 導讀，再照順序找內文各段；標題、小標、程式碼與連結不標。
enum TermMarks {
    // MARK: 標記的網址

    /// 文字上能點的地方只能帶網址，所以名詞用自訂的 scheme 帶編號，點了由文章頁攔下來開小卡。
    private static let scheme = "aihot-term"

    static func url(_ id: Int) -> URL { URL(string: "\(scheme):\(id)")! }

    static func id(_ url: URL) -> Int? {
        url.scheme == scheme ? Int(url.absoluteString.dropFirst(scheme.count + 1)) : nil
    }

    // MARK: 找位置

    /// 英文字母與數字：左右不能再接一個，不然就是更長的字的一部分。
    private static func joins(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        switch scalar.properties.generalCategory {
        case .decimalNumber, .letterNumber, .otherNumber:
            return true
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return scalar.value < 0x250 || (0x1E00...0x1EFF).contains(scalar.value) || (0xFF21...0xFF5A).contains(scalar.value)
        default:
            return false
        }
    }

    /// `term` 在 `text` 裡每一個單獨出現的位置。和網站後端同一條規則（modules/glossary/backend/text.ts 的 find）：
    /// 英文與數字不能是更長的字的一部分（Arc 不在 Search 裡，GPT-6 不在 GPT-6.2 裡），中文沒有這個限制。
    static func places(of term: String, in text: String) -> [Range<String.Index>] {
        guard let first = term.first, let last = term.last else { return [] }
        var out: [Range<String.Index>] = []
        var from = text.startIndex
        while from < text.endIndex, let range = text.range(of: term, options: .literal, range: from..<text.endIndex) {
            from = text.index(after: range.lowerBound)
            if joins(first), range.lowerBound > text.startIndex, joins(text[text.index(before: range.lowerBound)]) { continue }
            if joins(last), range.upperBound < text.endIndex {
                let next = text[range.upperBound]
                if joins(next) { continue }
                let after = text.index(after: range.upperBound)
                if next == ".", after < text.endIndex, text[after].isASCII, text[after].isNumber { continue }
            }
            out.append(range)
        }
        return out
    }

    // MARK: 標上去

    /// 導讀與內文裡帶名詞的那些字，`InlineRun.term` 會是名詞的編號；文字本身不變。
    static func mark(_ terms: [ArticleTerm], summary: String, blocks: [HTMLBlock]) -> (summary: [InlineRun], blocks: [HTMLBlock]) {
        var passages: [[InlineRun]] = [[InlineRun(text: summary)]]
        for block in blocks {
            switch block {
            case let .paragraph(runs), let .quote(runs): passages.append(runs)
            case let .list(_, items): passages.append(contentsOf: items)
            default: break
            }
        }
        let marked = place(terms, in: passages)
        var next = 1
        func take() -> [InlineRun] { defer { next += 1 }; return marked[next] }
        let out = blocks.map { block -> HTMLBlock in
            switch block {
            case .paragraph: .paragraph(take())
            case .quote: .quote(take())
            case let .list(ordered, items): .list(ordered: ordered, items: items.map { _ in take() })
            default: block
            }
        }
        return (marked[0], out)
    }

    private struct Spot: Hashable { var passage: Int, run: Int }
    private struct Mark { var range: Range<String.Index>, term: Int }

    /// 長的詞先佔位置（「Kimi K3」先於「Kimi」），兩個標記不重疊。
    private static func place(_ terms: [ArticleTerm], in passages: [[InlineRun]]) -> [[InlineRun]] {
        var marks: [Spot: [Mark]] = [:]
        search: for term in terms.sorted(by: { $0.surface.count > $1.surface.count }) {
            for (p, runs) in passages.enumerated() {
                for (r, run) in runs.enumerated() where run.link == nil && !run.code {
                    let spot = Spot(passage: p, run: r)
                    let free = places(of: term.surface, in: run.text).first { range in !(marks[spot] ?? []).contains { $0.range.overlaps(range) } }
                    if let free {
                        marks[spot, default: []].append(Mark(range: free, term: term.id))
                        continue search
                    }
                }
            }
        }
        return passages.enumerated().map { p, runs in
            runs.enumerated().flatMap { r, run in split(run, marks[Spot(passage: p, run: r)] ?? []) }
        }
    }

    private static func split(_ run: InlineRun, _ marks: [Mark]) -> [InlineRun] {
        var out: [InlineRun] = []
        var at = run.text.startIndex
        func piece(_ range: Range<String.Index>, term: Int?) {
            guard !range.isEmpty else { return }
            var part = run
            part.text = String(run.text[range])
            part.term = term
            out.append(part)
        }
        for mark in marks.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            piece(at..<mark.range.lowerBound, term: nil)
            piece(mark.range, term: mark.term)
            at = mark.range.upperBound
        }
        piece(at..<run.text.endIndex, term: nil)
        return out
    }
}
