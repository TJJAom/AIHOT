import XCTest
@testable import AIHot

/// 只存在這台裝置的小東西：已讀、閱讀足跡、接著讀的順序。
final class StoreTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "store-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func item(_ id: String) -> FeedItem {
        FeedItem(id: id, title: "標題 \(id)", summary: nil, reason: nil, source: SourceRef(name: "來源"), publishedAt: nil,
                 timelineAt: "2026-12-22T01:00:00.000Z", category: "industry", tags: [], score: 80, selected: true,
                 channel: "news", x: nil, sameEvent: nil)
    }

    private func card(_ id: String, members: [String]?) -> TimelineCard {
        TimelineCard(key: "k-\(id)", anchorAt: "2026-12-22T01:00:00.000Z", item: item(id),
                     group: GroupInfo(factId: "f", additionalSourceCount: 1, reportCount: 2, memberIds: members))
    }

    // MARK: 已讀

    /// 有分組的精選：打開代表稿，同一件事的其他報導一起算已讀，卡片才不會一直留在「只看未讀」。
    func testOpeningTheRepresentativeMarksTheWholeGroupRead() {
        let store = ReadStore(defaults: defaults)
        let grouped = card("a", members: ["a", "b"])
        XCTAssertTrue(store.isUnread(grouped))
        store.rememberGroup(of: grouped)
        store.markRead("a", category: "industry")
        XCTAssertEqual(store.ids, ["a", "b"])
        XCTAssertFalse(store.isUnread(grouped))
        // 之後分組又多了一家報導：重新算未讀。
        XCTAssertTrue(store.isUnread(card("a", members: ["a", "b", "c"])))
        // 足跡只算一篇。
        XCTAssertEqual(store.total, 1)
        XCTAssertEqual(store.daily[DateText.todayKey], 1)
        XCTAssertEqual(store.categories, ["industry": 1])
    }

    func testMarkUnreadOnlyTouchesOneItemAndDoesNotCountTwice() {
        let store = ReadStore(defaults: defaults)
        store.rememberGroup(of: card("a", members: ["a", "b"]))
        store.markRead("a")
        store.markUnread("a")
        XCTAssertEqual(store.ids, ["b"])
        store.markUnread("沒讀過的")
        XCTAssertEqual(ReadStore(defaults: defaults).ids, ["b"])
        store.markRead("a")
        XCTAssertEqual(store.total, 1, "標回未讀再打開，不重複計入足跡")
    }

    func testMarkingAWholeDayReadIsNotReading() {
        let store = ReadStore(defaults: defaults)
        ["a", "b", "c"].forEach { store.markRead($0, counted: false) }
        XCTAssertEqual(store.ids.count, 3)
        XCTAssertEqual(store.total, 0)
        XCTAssertTrue(store.daily.isEmpty)
    }

    // MARK: 接著讀

    func testReadingQueueNext() {
        let queue = ReadingQueue()
        queue.set([item("a"), item("b"), item("c")])
        XCTAssertEqual(queue.next(after: "a")?.id, "b")
        XCTAssertEqual(queue.next(after: "a") { $0.id != "b" }?.id, "c")
        XCTAssertNil(queue.next(after: "c"))
        XCTAssertNil(queue.next(after: "不在清單裡"))
        queue.set(entries: [])
        XCTAssertNil(queue.next(after: "a"))
    }

    /// 日報的「接著讀」照版面順序，每篇只出現一次，下架的不算。
    func testReportQueueFollowsThePaper() throws {
        let bundle = Bundle(for: Self.self)
        let url = bundle.url(forResource: "daily-latest", withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: "daily-latest", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/daily-latest.json")
        let report = try XCTUnwrap(JSONDecoder().decode(ReportLatestPage.self, from: Data(contentsOf: url)).report)
        let queue = ReadingQueue()
        queue.set(report)
        let entries = queue.entries
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        if let lead = leadStoryOf(report)?.itemId { XCTAssertEqual(entries.first?.id, lead) }
        let firstPage = try XCTUnwrap(pagesOf(report).first?.items.first { $0.available && $0.itemId != nil })
        XCTAssertTrue(entries.contains { $0.id == firstPage.itemId })
    }
}
