import SwiftUI
import XCTest
@testable import AIHot

/// 主題目錄與自訂主題。
final class ThemeTests: XCTestCase {
    func testThirtyBuiltInThemesWithUniqueIDs() {
        XCTAssertEqual(AppTheme.all.count, 30)
        XCTAssertEqual(Set(AppTheme.all.map(\.id)).count, 30)
        XCTAssertEqual(Set(AppTheme.all.map(\.name)).count, 30)
        XCTAssertFalse(AppTheme.all.contains { $0.id == AppTheme.customID })
        // 主題頁的三個分組剛好涵蓋全部。
        XCTAssertEqual(AppTheme.themes(.system).count + AppTheme.themes(.light).count + AppTheme.themes(.dark).count, 30)
        // 已存的主題 id 找不到（例如日後移除）時退回預設。
        XCTAssertEqual(AppTheme.find("不存在的主題").id, AppTheme.default.id)
    }

    func testCustomThemeFollowsBaseAndKeepsAccentReadable() {
        // 亮黃放在白底：強調色要被壓深到看得清楚。
        let light = AppTheme.custom(accent: 0xFFE000, base: .white, tinted: false)
        XCTAssertEqual(light.id, AppTheme.customID)
        XCTAssertEqual(light.appearance, .light)
        XCTAssertNotEqual(light.light.accent.rgbHex, 0xFFE000)
        XCTAssertGreaterThanOrEqual(ColorMath.contrast(light.light.accent.rgbHex, 0xFFFFFF), 3.5)

        // 純黑底：最底層維持全黑；極光綠本來就清楚，不動。
        let black = AppTheme.custom(accent: 0x3DE0B0, base: .black, tinted: true)
        XCTAssertEqual(black.appearance, .dark)
        XCTAssertEqual(black.dark.background.rgbHex, 0x000000)
        XCTAssertEqual(black.dark.accent.rgbHex, 0x3DE0B0)

        // 染色開關只影響底色，不影響文字顏色。
        let tinted = AppTheme.custom(accent: 0xB3121D, base: .paper, tinted: true)
        let plain = AppTheme.custom(accent: 0xB3121D, base: .paper, tinted: false)
        XCTAssertNotEqual(tinted.light.background.rgbHex, plain.light.background.rgbHex)
        XCTAssertEqual(tinted.light.text.rgbHex, plain.light.text.rgbHex)
    }
}
