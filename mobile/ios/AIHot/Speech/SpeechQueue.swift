import Foundation

/// 佇列裡的一則：一篇精選、文章的一節，或日報的一條。
struct SpeechItem: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    /// 要唸的文字，已切成小段。
    var chunks: [String]
    /// 有對應文章時，可從播放清單開啟。
    var itemID: String?
}

/// 把畫面上的內容排成要唸的佇列（純資料轉換，不碰語音引擎）。
enum SpeechQueue {
    /// 整份唸完大約幾分鐘：標準語速一分鐘約 260 個字，至少 1 分鐘。
    static func minutes(_ items: [SpeechItem]) -> Int {
        let characters = items.reduce(0) { $0 + $1.chunks.reduce(0) { $0 + $1.count } }
        return max(1, Int((Double(characters) / 260).rounded()))
    }

    // MARK: 精選

    /// 精選卡片：標題、摘要、推薦理由，一張卡片一則。
    static func featured(_ items: [FeedItem]) -> [SpeechItem] {
        items.compactMap { item in
            var texts = [SpeechText.sentence(item.title)]
            if let s = item.summary, !s.isEmpty { texts.append(s) }
            if let r = item.reason, !r.isEmpty { texts.append("推薦理由：\(r)") }
            let chunks = SpeechText.chunks(texts)
            guard !chunks.isEmpty else { return nil }
            return SpeechItem(id: item.id, title: item.title, subtitle: item.source.name, chunks: chunks, itemID: item.id)
        }
    }

    // MARK: 文章

    /// 一篇文章：先唸標題與 AI 導讀，內文依小標分節，一節一則，播放清單就是文章目錄。
    static func article(_ item: SiteItemDetail, blocks: [HTMLBlock]) -> [SpeechItem] {
        var out: [SpeechItem] = []
        var intro = [SpeechText.sentence(item.title), "來源：\(item.source.name)。"]
        if let s = item.summary, !s.isEmpty { intro.append(s) }
        out.append(SpeechItem(id: "\(item.id)#intro", title: item.title, subtitle: "AI 導讀",
                              chunks: SpeechText.chunks(intro), itemID: item.id))
        for (i, section) in sections(blocks).enumerated() {
            var texts = section.texts
            if let t = section.title { texts.insert(SpeechText.sentence(t), at: 0) }
            let chunks = SpeechText.chunks(texts)
            guard !chunks.isEmpty else { continue }
            out.append(SpeechItem(id: "\(item.id)#\(i)", title: section.title ?? "內文", subtitle: item.title,
                                  chunks: chunks, itemID: item.id))
        }
        return out
    }

    /// 內文依小標分節；程式碼、圖片、表格不唸。
    static func sections(_ blocks: [HTMLBlock]) -> [(title: String?, texts: [String])] {
        var out: [(title: String?, texts: [String])] = []
        var title: String?
        var texts: [String] = []
        func flush() {
            if title != nil || !texts.isEmpty { out.append((title: title, texts: texts)) }
            title = nil; texts = []
        }
        for block in blocks {
            switch block {
            case let .heading(_, inline, _):
                flush()
                title = plain(inline)
            case let .paragraph(inline):
                texts.append(plain(inline))
            case let .quote(inline):
                texts.append(plain(inline))
            case let .list(_, items):
                texts.append(contentsOf: items.map(plain))
            case .code, .image, .table, .rule:
                break
            }
        }
        flush()
        return out
    }

    static func plain(_ runs: [InlineRun]) -> String { runs.map(\.text).joined() }

    // MARK: 日報、週報、月報

    /// 一期報紙：開場與頭條、各版的每一條、快訊。已下架的內容不唸。
    static func report(_ report: ReportDetail, kind: ReportKind) -> [SpeechItem] {
        var out: [SpeechItem] = []
        let lead = leadStoryOf(report)
        let prefix = "\(report.kind)-\(report.key)"

        var opening = ["\(AppCopy.spokenName)\(kind.name)，\(reportPeriodText(kind: kind, key: report.key))。"]
        let headline = report.lead?.title ?? lead?.title
        if let headline { opening.append("頭條：\(SpeechText.sentence(headline))") }
        if let p = report.lead?.leadParagraph, !p.isEmpty { opening.append(p) }
        else if let s = lead?.summary, !s.isEmpty { opening.append(s) }
        else if let o = report.overview, !o.isEmpty { opening.append(o) }
        out.append(SpeechItem(id: "\(prefix)#lead", title: headline ?? "\(kind.name)開場", subtitle: "頭條",
                              chunks: SpeechText.chunks(opening), itemID: lead?.itemId))

        for page in pagesOf(report) {
            var first = true
            for c in page.items where c.available {
                var texts: [String] = []
                if first {
                    texts.append("\(page.label)。")
                    if let s = page.summary, !s.isEmpty { texts.append(s) }
                    first = false
                }
                texts.append(SpeechText.sentence(c.title))
                if let s = c.summary, !s.isEmpty { texts.append(s) }
                out.append(SpeechItem(id: "\(prefix)#\(page.id)-\(citationKey(c))", title: c.title,
                                      subtitle: "\(page.label) · \(c.sourceName)",
                                      chunks: SpeechText.chunks(texts), itemID: c.itemId))
            }
        }

        let flashes = report.flashes.filter(\.available)
        if !flashes.isEmpty {
            let texts = ["快訊。"] + flashes.map { SpeechText.sentence($0.title) }
            out.append(SpeechItem(id: "\(prefix)#flash", title: "快訊", subtitle: "\(flashes.count) 條",
                                  chunks: SpeechText.chunks(texts), itemID: nil))
        }

        if !out.isEmpty {
            out[out.count - 1].chunks.append("以上是這一期的\(kind.name)，每一條的原文連結都在 App 裡。")
        }
        return out.filter { !$0.chunks.isEmpty }
    }
}
