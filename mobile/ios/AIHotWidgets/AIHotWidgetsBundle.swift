import SwiftUI
import WidgetKit

// 日耕的桌面小工具：今日精選與熱點榜，主畫面和鎖定畫面都能放。
// 小工具自己讀網站的公開 API，不經過 App、也不和 App 共用資料，所以不跟著 App 裡選的主題換色。

@main
struct AIHotWidgetsBundle: WidgetBundle {
    var body: some Widget {
        HeadlinesWidget()
        HotWidget()
    }
}
