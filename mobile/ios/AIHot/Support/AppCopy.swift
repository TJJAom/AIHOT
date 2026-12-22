import Foundation

/// 這個 App 自己的名稱與用詞，集中在一處。
enum AppCopy {
    /// App 名稱。
    static let name = "日耕"
    /// 網站名稱：圖卡、鎖定畫面。
    static let siteName = "日耕 AI 熱點"
    /// 唸出來的名稱：日報開場。
    static let spokenName = "日耕 AI 熱點"
    /// 報名的前半：「AI 日報」的 AI。
    static let reportWord = "AI"
    /// 用聽的這件事怎麼稱呼。
    static let listen = "播報"
    /// 鎖定畫面播放器的封面（Assets 裡的圖）。
    static let artwork = "IconPreview-D14"
    /// 調字級時的預覽文字。
    static let readingSample = "每天早上八點，日耕把前一天的 AI 大事整理成一份日報。"
    /// 可以對 Siri 說的話（和 AppShortcutsProvider 裡的第一句相同）。
    static let siriPhrases = ["日耕的今日精選", "日耕的熱點榜"]
}
