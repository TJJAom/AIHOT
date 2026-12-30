import XCTest
@testable import AIHot

/// 純邏輯：日期加減、閱讀足跡、顏色運算、播報文字與佇列、深連結。
final class CoreLogicTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        if let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: name, withExtension: "json") {
            return try Data(contentsOf: url)
        }
        // 不經測試 bundle 執行時（例如命令列），直接從原始碼旁的 Fixtures 讀。
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("找不到夾具 \(name).json") }
        return try Data(contentsOf: url)
    }

    // MARK: 日期

    func testAddDaysCrossesMonthYearAndLeapDay() {
        XCTAssertEqual(DateText.addDays("2026-12-22", -1), "2026-12-21")
        XCTAssertEqual(DateText.addDays("2026-03-01", -1), "2026-02-28")
        XCTAssertEqual(DateText.addDays("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(DateText.addDays("2028-02-28", 1), "2028-02-29")
        XCTAssertEqual(DateText.addDays("2026-12-22", 0), "2026-12-22")
        XCTAssertEqual(DateText.addDays("不是日期", 3), "不是日期")
    }

    // MARK: 閱讀足跡

    func testStreakCountsBackFromTodayOrYesterday() {
        let today = "2026-12-22"
        XCTAssertEqual(ReadingMath.streak(daily: [:], today: today), 0)
        XCTAssertEqual(ReadingMath.streak(daily: ["2026-12-22": 2], today: today), 1)
        // 今天還沒讀：從昨天起算，不歸零。
        XCTAssertEqual(ReadingMath.streak(daily: ["2026-12-21": 1, "2026-12-20": 3], today: today), 2)
        // 中間斷一天就停。
        XCTAssertEqual(ReadingMath.streak(daily: ["2026-12-22": 1, "2026-12-21": 1, "2026-12-19": 5], today: today), 2)
        // 前天讀過、昨天和今天都沒讀：已經斷了。
        XCTAssertEqual(ReadingMath.streak(daily: ["2026-12-20": 4], today: today), 0)
    }

    func testLastDaysIsOldestFirstAndFillsZero() {
        let days = ReadingMath.lastDays(7, daily: ["2026-12-22": 3, "2026-12-19": 1], today: "2026-12-22")
        XCTAssertEqual(days.map(\.day), ["2026-12-16", "2026-12-17", "2026-12-18", "2026-12-19", "2026-12-20", "2026-12-21", "2026-12-22"])
        XCTAssertEqual(days.map(\.count), [0, 0, 0, 1, 0, 0, 3])
    }

    func testPrunedDropsOldDaysAndTopCategoriesAreStable() {
        let kept = ReadingMath.pruned(["2026-12-22": 1, "2026-08-01": 9, "2026-08-25": 2], today: "2026-12-22", keep: 120)
        XCTAssertEqual(kept, ["2026-12-22": 1, "2026-08-25": 2])
        let top = ReadingMath.topCategories(["paper": 2, "industry": 5, "tip": 2, "opinion": 0], limit: 3)
        XCTAssertEqual(top.map(\.key), ["industry", "paper", "tip"])
    }

    func testReadingMinutesCountWhatIsActuallyRead() {
        XCTAssertEqual(ReadingMath.minutes(characters: 0), 1)
        XCTAssertEqual(ReadingMath.minutes(characters: 900), 2)
        let html = "<h2>小標</h2><p>十個字的一段內文字</p><ul><li>甲乙</li><li>丙丁</li></ul><pre><code>abcdefgh</code></pre>"
        let blocks = HTMLBlockParser.parse(html, baseURL: URL(string: "https://aihot.dayacre.com")!)
        // 小標 2、段落 9、清單 4；程式碼 8 個字只算一半。
        XCTAssertEqual(blocks.reduce(0) { $0 + $1.characterCount }, 19)
    }

    // MARK: 顏色

    func testContrastAndLuminance() {
        XCTAssertEqual(ColorMath.luminance(0xFFFFFF), 1, accuracy: 0.0001)
        XCTAssertEqual(ColorMath.luminance(0x000000), 0, accuracy: 0.0001)
        XCTAssertEqual(ColorMath.contrast(0x000000, 0xFFFFFF), 21, accuracy: 0.01)
        XCTAssertEqual(ColorMath.contrast(0x176B75, 0x176B75), 1, accuracy: 0.0001)
        XCTAssertEqual(ColorMath.mix(0x000000, 0xFFFFFF, 0.5), 0x808080)
        XCTAssertEqual(ColorMath.hex(r: 2, g: -1, b: 0.5), 0xFF0080)
    }

    func testReadableAccentReachesMinimumContrast() {
        // 亮黃放在白底上看不清楚：要被壓深到對比足夠，而且仍然是偏黃的顏色。
        let onWhite = ColorMath.readable(0xFFE000, on: 0xFFFFFF)
        XCTAssertGreaterThanOrEqual(ColorMath.contrast(onWhite, 0xFFFFFF), 3.6)
        let c = ColorMath.components(onWhite)
        XCTAssertGreaterThan(c.r, c.b)
        // 深藍放在黑底上：要被提亮。
        let onBlack = ColorMath.readable(0x001060, on: 0x000000)
        XCTAssertGreaterThanOrEqual(ColorMath.contrast(onBlack, 0x000000), 3.6)
        // 本來就夠清楚的不動。
        XCTAssertEqual(ColorMath.readable(0x176B75, on: 0xFFFFFF), 0x176B75)
        XCTAssertEqual(ColorMath.onColor(0xC6FF00), 0x111111)
        XCTAssertEqual(ColorMath.onColor(0x176B75), 0xFFFFFF)
    }

    // MARK: 名詞標記

    private func term(_ id: Int, _ surface: String) -> ArticleTerm {
        ArticleTerm(id: id, surface: surface, name: surface, kindLabel: "術語", gloss: "解釋。", note: "", link: nil, articles: 1)
    }

    private func marks(_ runs: [InlineRun]) -> [String] { runs.compactMap { run in run.term.map { "\($0):\(run.text)" } } }

    /// 和網站後端同一條規則：英文與數字要單獨出現，中文不必。
    func testTermsAreFoundOnlyAsWholeWords() {
        func found(_ term: String, _ text: String) -> [Int] {
            TermMarks.places(of: term, in: text).map { text.distance(from: text.startIndex, to: $0.lowerBound) }
        }
        XCTAssertEqual(found("GPT-6", "GPT-6.2 比 GPT-6 快"), [10])
        XCTAssertEqual(found("Arc", "Search 與 Arc"), [9])
        XCTAssertEqual(found("強化學習", "採用強化學習訓練，強化學習很慢"), [2, 9])
        XCTAssertEqual(found("API", "OpenAI的 API"), [8])
        XCTAssertEqual(found("Kimi", "Kimi-K3 與 Kimi"), [0, 10])
        XCTAssertEqual(found("GPT-6", "用的是 GPT-6。"), [4])
        XCTAssertEqual(found("", "空的"), [])
    }

    func testEachTermIsMarkedOnceFromTheSummaryDown() {
        let html = "<h2>Etched 是誰</h2><p>Etched 用 Kimi-K3 測試，roofline 很高。</p><ul><li>roofline 又出現一次</li><li>Kimi 也有</li></ul>"
        let blocks = HTMLBlockParser.parse(html, baseURL: URL(string: "https://aihot.dayacre.com")!)
        let marked = TermMarks.mark([term(1, "Etched"), term(2, "Kimi"), term(3, "Kimi-K3"), term(4, "roofline"), term(5, "沒出現")],
                                    summary: "OpenAI 與 Etched 合作。", blocks: blocks)
        // 導讀先標；標題不標；長的詞先佔位置，短的標在下一個出現的地方；每個詞只標一次。
        XCTAssertEqual(marks(marked.summary), ["1:Etched"])
        guard case let .heading(_, heading, _) = marked.blocks[0], case let .paragraph(paragraph) = marked.blocks[1],
              case let .list(_, items) = marked.blocks[2] else { return XCTFail("區塊的順序與種類不變") }
        XCTAssertEqual(marks(heading), [])
        XCTAssertEqual(marks(paragraph), ["3:Kimi-K3", "4:roofline"])
        XCTAssertEqual(items.map(marks), [[], ["2:Kimi"]])
        // 文字一個字都不變：朗讀與閱讀時間照舊。
        XCTAssertEqual(marked.summary.map(\.text).joined(), "OpenAI 與 Etched 合作。")
        XCTAssertEqual(marked.blocks.map(\.characterCount), blocks.map(\.characterCount))
        XCTAssertEqual(TermMarks.mark([], summary: "", blocks: blocks).blocks, blocks)
    }

    func testLinksAndCodeAreNotMarked() {
        let html = "<p><a href=\"/x\">Etched</a> 的 <code>Etched</code> 與 <strong>Etched</strong></p>"
        let marked = TermMarks.mark([term(1, "Etched")], summary: "", blocks: HTMLBlockParser.parse(html, baseURL: URL(string: "https://aihot.dayacre.com")!))
        guard case let .paragraph(runs) = marked.blocks[0] else { return XCTFail("應為段落") }
        XCTAssertEqual(runs.filter { $0.term != nil }, [InlineRun(text: "Etched", bold: true, term: 1)])
        XCTAssertEqual(TermMarks.id(TermMarks.url(42)), 42)
        XCTAssertNil(TermMarks.id(URL(string: "https://aihot.dayacre.com/42")!))
    }

    // MARK: 播報文字

    func testSentencesKeepQuotesAndDecimals() {
        let s = SpeechText.sentences("OpenAI 發表 GPT-5.5。他說：「很快就會開放！」接著是下一步？")
        XCTAssertEqual(s, ["OpenAI 發表 GPT-5.5。", "他說：「很快就會開放！」", "接著是下一步？"])
        XCTAssertEqual(SpeechText.sentence("沒有句號的標題"), "沒有句號的標題。")
        XCTAssertEqual(SpeechText.sentence("已經有問號了嗎？"), "已經有問號了嗎？")
        XCTAssertEqual(SpeechText.clean("看這裡 https://example.com/a?b=1 就好\n\n  下一行"), "看這裡 就好 下一行")
    }

    func testChunksRespectLimitAndLoseNothing() {
        let sentence = "這是一句剛好二十個字左右的測試句子用來切段。"
        let text = String(repeating: sentence, count: 30)
        let chunks = SpeechText.chunks([text], limit: 100)
        XCTAssertGreaterThan(chunks.count, 5)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 100 })
        XCTAssertEqual(chunks.joined(), text)
        // 沒有標點的超長字串：硬切，仍然不掉字。
        let long = String(repeating: "字", count: 950)
        let hard = SpeechText.chunks([long], limit: 100)
        XCTAssertTrue(hard.allSatisfy { $0.count <= 200 })
        XCTAssertEqual(hard.joined(), long)
        XCTAssertEqual(SpeechText.chunks(["", "   "]), [])
    }

    // MARK: 播報佇列

    func testArticleQueueFollowsHeadings() throws {
        let item = try JSONDecoder().decode(SiteItemDetail.self, from: fixture("item"))
        let blocks = HTMLBlockParser.parse(item.body!.zh!, baseURL: URL(string: "https://aihot.dayacre.com")!)
        let queue = SpeechQueue.article(item, blocks: blocks)
        // 導讀一則，加上四個小標各一則。
        XCTAssertEqual(queue.count, 5)
        XCTAssertEqual(queue[0].subtitle, "AI 導讀")
        XCTAssertTrue(queue[0].chunks.joined().contains(item.title))
        XCTAssertTrue(queue.allSatisfy { $0.itemID == item.id && !$0.chunks.isEmpty })
        XCTAssertEqual(Set(queue.map(\.id)).count, queue.count)
    }

    func testSectionsSkipCodeAndTables() {
        let html = "<p>前言</p><h2 id=\"a\">第一節</h2><p>內容一</p><pre><code>let a = 1</code></pre><ul><li>甲</li><li>乙</li></ul><h2>第二節</h2><blockquote><p>引言</p></blockquote>"
        let blocks = HTMLBlockParser.parse(html, baseURL: URL(string: "https://aihot.dayacre.com")!)
        let sections = SpeechQueue.sections(blocks)
        XCTAssertEqual(sections.map { $0.title ?? "" }, ["", "第一節", "第二節"])
        XCTAssertEqual(sections[1].texts, ["內容一", "甲", "乙"])
        XCTAssertEqual(sections[2].texts, ["引言"])
    }

    func testReportQueueCoversEveryAvailableStoryOnce() throws {
        let latest = try JSONDecoder().decode(ReportLatestPage.self, from: fixture("daily-latest"))
        let report = try XCTUnwrap(latest.report)
        let queue = SpeechQueue.report(report, kind: .daily)
        XCTAssertFalse(queue.isEmpty)
        XCTAssertEqual(queue[0].subtitle, "頭條")
        XCTAssertTrue(queue[0].chunks[0].hasPrefix("日耕 AI 熱點日報"))
        XCTAssertEqual(Set(queue.map(\.id)).count, queue.count)
        let stories = pagesOf(report).flatMap(\.items).filter(\.available)
        for story in stories {
            XCTAssertEqual(queue.filter { $0.title == story.title && $0.subtitle.contains(story.sourceName) }.count, 1, story.title)
        }
        XCTAssertTrue(queue.last!.chunks.last!.contains("以上是這一期的日報"))
        XCTAssertGreaterThan(SpeechQueue.minutes(queue), 1)
        XCTAssertEqual(SpeechQueue.minutes([]), 1)
    }

    func testFeaturedQueueFromTimeline() throws {
        let page = try JSONDecoder().decode(TimelineResponse.self, from: fixture("timeline"))
        let items = page.cards.map(\.item)
        let queue = SpeechQueue.featured(items)
        XCTAssertEqual(queue.map(\.id), items.map(\.id))
        XCTAssertTrue(queue.allSatisfy { $0.chunks.first?.isEmpty == false })
    }

    // MARK: 深連結

    func testDeepLinksForShortcutsAndSchemes() {
        XCTAssertEqual(DeepLink(url: URL(string: "aihot://daily")!), .latestDaily)
        XCTAssertEqual(DeepLink(url: URL(string: "aihot://daily/2026-12-21")!), .daily(key: "2026-12-21"))
        XCTAssertEqual(DeepLink(url: URL(string: "aihot://hot")!), .hot)
        XCTAssertEqual(DeepLink(url: URL(string: "aihot://search")!), .search)
        XCTAssertEqual(DeepLink(url: URL(string: "aihot://favorites")!), .favorites)
        XCTAssertNil(DeepLink(url: URL(string: "aihot://unknown/x")!))
        XCTAssertEqual(DeepLink(shortcutType: "com.dayacre.aihot.daily"), .latestDaily)
        XCTAssertEqual(DeepLink(shortcutType: "com.dayacre.aihot.hot"), .hot)
        XCTAssertEqual(DeepLink(shortcutType: "com.dayacre.aihot.search"), .search)
        XCTAssertEqual(DeepLink(shortcutType: "com.dayacre.aihot.favorites"), .favorites)
        XCTAssertNil(DeepLink(shortcutType: "com.dayacre.aihot.other"))
        // 自己產生的網址要能讀回來（桌面小工具用）。
        for link in [DeepLink.item(id: "abc"), .story(publicId: "s1"), .daily(key: "2026-12-22"), .latestDaily, .hot, .search, .favorites] {
            XCTAssertEqual(link.url.flatMap { DeepLink(url: $0) }, link)
        }
    }

    // MARK: Siri

    func testSpokenListNumbersEachTitle() {
        XCTAssertEqual(SpeechText.list(opening: "今天的精選，", titles: ["甲", "乙"]), "今天的精選，第一則，甲。第二則，乙。")
        XCTAssertEqual(SpeechText.list(opening: "開場，", titles: []), "開場，")
        XCTAssertFalse(SpeechText.list(opening: "", titles: ["1", "2", "3", "4", "5", "6"]).contains("6"))
    }
}
