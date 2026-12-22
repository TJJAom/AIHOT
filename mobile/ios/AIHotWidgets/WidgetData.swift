import Foundation

/// 小工具讀資料的地方：網站的公開 API。讀到的最後一份存在小工具自己的暫存資料夾，
/// 連不上的時候先顯示上一次的，不讓小工具變空白。
enum WidgetAPI {
    /// 小工具選單裡的預覽最多等這麼久，讀不到就改用標明「範例」的內容。
    static let previewTimeout: TimeInterval = 2.5

    private static var baseURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: "AIHotAPIBaseURL") as? String
        return URL(string: raw ?? "https://aihot.dayacre.com")!
    }

    /// 最新的精選卡片（新的在前）；連不上時回上一次讀到的，都沒有就是 nil。
    static func timeline(limit: Int = 8, timeout: TimeInterval = 15) async -> [TimelineCard]? {
        let page: TimelineResponse? = await load("/api/site/timeline",
                                                 query: [URLQueryItem(name: "channel", value: "all"),
                                                         URLQueryItem(name: "limit", value: String(limit))],
                                                 cache: "timeline.json", timeout: timeout)
        return page?.cards
    }

    /// 過去 48 小時的熱點榜。
    static func hot(timeout: TimeInterval = 15) async -> HotResponse? {
        await load("/api/site/hot", cache: "hot.json", timeout: timeout)
    }

    private static func load<T: Decodable>(_ path: String, query: [URLQueryItem] = [], cache name: String,
                                           timeout: TimeInterval) async -> T? {
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent(name)
        if let data = try? await fetch(path, query: query, timeout: timeout), let value = try? JSONDecoder().decode(T.self, from: data) {
            if let file { try? data.write(to: file, options: .atomic) }
            return value
        }
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func fetch(_ path: String, query: [URLQueryItem], timeout: TimeInterval) async throws -> Data {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw URLError(.badURL)
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        request.setValue("AIHot-iOS-Widget/\(version)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
