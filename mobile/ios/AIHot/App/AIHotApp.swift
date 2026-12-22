import SwiftUI
import UserNotifications

@main
struct AIHotApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var themeStore = ThemeStore()
    @State private var favorites = FavoritesStore()
    @State private var readStore = ReadStore()
    @State private var readingQueue = ReadingQueue()
    @State private var speech = SpeechPlayer()

    var body: some Scene {
        WindowGroup {
            ThemedRoot {
                RootTabView()
            }
            .environment(themeStore)
            .environment(favorites)
            .environment(readStore)
            .environment(readingQueue)
            .environment(speech)
            .environment(appDelegate.push)
            .environment(appDelegate.router)
            .onOpenURL { url in
                if let link = DeepLink(url: url) { appDelegate.router.pending = link }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let push = PushManager()
    let router = DeepLinkRouter.shared

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { await push.refreshAuthorizationStatus() }
        return true
    }

    /// 從主畫面捷徑冷啟動：記下要去哪一頁；並指定 SceneDelegate 接之後（App 已在背景時）的捷徑。
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem, let link = DeepLink(shortcutType: item.type) { router.pending = link }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        push.didRegister(tokenData: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        push.didFailToRegister(error)
    }

    /// App 在前景時也顯示橫幅。
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// 使用者點通知 → 開對應文章。
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let link = DeepLink(userInfo: response.notification.request.content.userInfo) {
            await MainActor.run { router.pending = link }
        }
    }
}

/// 只做一件事：App 已經開著（在背景）時，接住主畫面長按圖示的捷徑（今日日報、熱點榜、搜尋、收藏）。
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        if let link = DeepLink(shortcutType: shortcutItem.type) {
            DeepLinkRouter.shared.pending = link
            completionHandler(true)
        } else {
            completionHandler(false)
        }
    }
}
