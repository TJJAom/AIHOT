import Foundation
import Observation

/// 推播、URL scheme、桌面小工具與主畫面捷徑的深連結目標。
enum DeepLink: Equatable {
    case item(id: String)
    case story(publicId: String)
    case daily(key: String)
    case latestDaily
    case hot
    case search
    case favorites

    init?(userInfo: [AnyHashable: Any]) {
        if let id = userInfo["itemId"] as? String { self = .item(id: id); return }
        if let s = userInfo["storyId"] as? String { self = .story(publicId: s); return }
        if let d = userInfo["dailyKey"] as? String { self = .daily(key: d); return }
        return nil
    }

    /// aihot://items/<id>、aihot://story/<publicId>、aihot://daily/<yyyy-mm-dd>、aihot://daily、aihot://hot、
    /// aihot://search、aihot://favorites；也接受網站 https 連結。
    init?(url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        let head: String?
        let value: String?
        if url.scheme == "aihot" {
            head = url.host; value = parts.first
        } else {
            head = parts.first; value = parts.dropFirst().first
        }
        switch (head, value) {
        case let ("items"?, v?): self = .item(id: v)
        case let ("story"?, v?): self = .story(publicId: v)
        case let ("daily"?, v?): self = .daily(key: v)
        case ("daily"?, nil): self = .latestDaily
        case ("hot"?, _): self = .hot
        case ("search"?, _): self = .search
        case ("favorites"?, _): self = .favorites
        default: return nil
        }
    }

    /// App 自己的網址（桌面小工具用）。
    var url: URL? {
        switch self {
        case let .item(id): URL(string: "aihot://items/\(id)")
        case let .story(publicId): URL(string: "aihot://story/\(publicId)")
        case let .daily(key): URL(string: "aihot://daily/\(key)")
        case .latestDaily: URL(string: "aihot://daily")
        case .hot: URL(string: "aihot://hot")
        case .search: URL(string: "aihot://search")
        case .favorites: URL(string: "aihot://favorites")
        }
    }

    /// 主畫面長按 App 圖示的捷徑（Info.plist 的 UIApplicationShortcutItemType，例如 com.dayacre.aihot.hot）。
    init?(shortcutType: String) {
        let name = shortcutType.split(separator: ".").last.map(String.init) ?? ""
        switch name {
        case "daily": self = .latestDaily
        case "hot": self = .hot
        case "search": self = .search
        case "favorites": self = .favorites
        default: return nil
        }
    }
}

@Observable
final class DeepLinkRouter {
    /// AppDelegate 與 SceneDelegate 共用同一個，捷徑和通知才送得到畫面。
    static let shared = DeepLinkRouter()
    var pending: DeepLink?
}
