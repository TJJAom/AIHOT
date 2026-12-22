import Foundation

/// 播報用的文字整理：拿掉網址與多餘空白，把長段落切成一句一句的小段。
/// 小段短，暫停、續播和跳下一則才跟手。
enum SpeechText {
    /// 語速選項；value 是 AVSpeechUtterance 的 rate（0.5 為系統預設語速）。
    static let rates: [(label: String, value: Double)] = [("慢", 0.44), ("標準", 0.5), ("快", 0.54), ("更快", 0.58)]
    static let defaultRate = 0.5

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 當成一句話唸：結尾沒有標點就補句號，朗讀時才會停頓。
    static func sentence(_ s: String) -> String {
        let text = clean(s)
        guard let last = text.last else { return "" }
        return "。！？；：.!?;:…」』”）)".contains(last) ? text : text + "。"
    }

    /// Siri 唸的清單：「第一則，…。第二則，…。」最多五則。
    static func list(opening: String, titles: [String]) -> String {
        let ordinals = ["第一則", "第二則", "第三則", "第四則", "第五則"]
        return opening + zip(ordinals, titles).map { "\($0)，\($1)。" }.joined()
    }

    /// 依句號、問號、驚嘆號、分號切句（引號、括號跟著前一句）。
    static func sentences(_ text: String) -> [String] {
        let enders: Set<Character> = ["。", "！", "？", "；", "!", "?", ";"]
        let closers: Set<Character> = ["」", "』", "”", "’", "）", ")", "》"]
        var out: [String] = []
        var current = ""
        var ended = false
        for ch in text {
            if ended, !closers.contains(ch), !enders.contains(ch) {
                out.append(current); current = ""; ended = false
            }
            // 英文句點後面接空白、而且這句已經夠長，也當成句尾（避免把 GPT-5.5 這類小數點切開）。
            let afterDot = ch == " " && current.last == "." && current.count >= 80
            current.append(ch)
            if enders.contains(ch) || afterDot { ended = true }
        }
        out.append(current)
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// 把多段文字切成每段不超過 limit 個字的小段（單句超過兩倍才硬切）。
    static func chunks(_ texts: [String], limit: Int = 220) -> [String] {
        var out: [String] = []
        for raw in texts {
            var current = ""
            for piece in sentences(clean(raw)) {
                if current.isEmpty {
                    current = piece
                } else if current.count + piece.count <= limit {
                    current += (current.last?.isASCII == true ? " " : "") + piece
                } else {
                    out.append(current); current = piece
                }
                while current.count > limit * 2 {
                    let cut = current.index(current.startIndex, offsetBy: limit)
                    out.append(String(current[..<cut]))
                    current = String(current[cut...])
                }
            }
            if !current.isEmpty { out.append(current) }
        }
        return out
    }
}
