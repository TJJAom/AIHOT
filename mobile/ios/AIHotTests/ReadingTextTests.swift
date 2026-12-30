import SwiftUI
import XCTest
@testable import AIHot

/// 閱讀文字有兩種畫法：可選取時是 UITextView，關掉時是 Text。切換開關時版面不能跳動。
@MainActor
final class ReadingTextTests: XCTestCase {
    private func size(_ runs: [InlineRun], selectable: Bool) -> CGSize {
        let suite = "reading-text-\(UUID().uuidString)"
        let store = ThemeStore(defaults: UserDefaults(suiteName: suite)!)
        store.selectableText = selectable
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let view = ReadingText(runs, size: 17, lineSpacing: 6).frame(width: 330).environment(store)
        return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 330, height: 10_000))
    }

    func testBothRenderingsTakeTheSameSpace() {
        let line = String(repeating: "國", count: 12)
        let paragraph = String(repeating: "國", count: 100)
        for runs in [[InlineRun(text: line)], [InlineRun(text: paragraph)], [InlineRun(text: paragraph), InlineRun(text: line, term: 1), InlineRun(text: paragraph)]] {
            let on = size(runs, selectable: true), off = size(runs, selectable: false)
            XCTAssertEqual(on.height, off.height, accuracy: 3, "可選取 \(on)，不可選取 \(off)")
            XCTAssertEqual(on.width, 330, accuracy: 0.5)
        }
        XCTAssertGreaterThan(size([InlineRun(text: paragraph)], selectable: true).height, 100, "長段落要換行")
    }
}
