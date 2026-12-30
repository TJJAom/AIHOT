import SafariServices
import SwiftUI

/// 要在 App 裡開的網頁。
struct WebLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }

    /// 只收一般網址；SFSafariViewController 遇到別的 scheme 會直接當掉。
    init?(_ raw: String) {
        guard let url = URL(string: raw), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        self.url = url
    }

    /// 查不到維基百科、也不知道官網的名詞，用搜尋代替。
    static func search(_ words: String) -> WebLink? {
        var components = URLComponents(string: "https://www.google.com/search")!
        components.queryItems = [URLQueryItem(name: "q", value: words)]
        return components.url.flatMap { WebLink($0.absoluteString) }
    }
}

/// App 內的網頁（系統的 Safari 畫面）。按「完成」就回到原來那一頁、原來的位置。
struct WebPage: UIViewControllerRepresentable {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let link: WebLink

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: link.url)
        controller.dismissButtonStyle = .done
        controller.preferredControlTintColor = UIColor(palette.accent)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {
        context.coordinator.close = { dismiss() }
    }

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        var close: () -> Void = {}
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { close() }
    }
}
