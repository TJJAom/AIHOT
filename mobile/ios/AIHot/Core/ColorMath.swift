import Foundation

/// 顏色運算（24-bit RGB 整數），自訂主題用。純函式，不依賴 UIKit。
enum ColorMath {
    static func components(_ hex: UInt32) -> (r: Double, g: Double, b: Double) {
        (r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }

    static func hex(r: Double, g: Double, b: Double) -> UInt32 {
        func channel(_ v: Double) -> UInt32 { UInt32((min(1, max(0, v)) * 255).rounded()) }
        return (channel(r) << 16) | (channel(g) << 8) | channel(b)
    }

    /// WCAG 相對亮度（0 黑到 1 白）。
    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let c = components(hex)
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    /// WCAG 對比（1 到 21）。
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// 兩色混合：t=0 得 a，t=1 得 b。
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        let x = components(a), y = components(b)
        return hex(r: x.r + (y.r - x.r) * t, g: x.g + (y.g - x.g) * t, b: x.b + (y.b - x.b) * t)
    }

    /// 把強調色往黑或白推，直到在底色上的對比不低於 minimum，文字與圖示才看得清楚。
    static func readable(_ accent: UInt32, on background: UInt32, minimum: Double = 3.6) -> UInt32 {
        if contrast(accent, background) >= minimum { return accent }
        let target: UInt32 = luminance(background) > 0.5 ? 0x000000 : 0xFFFFFF
        for step in 1...25 {
            let candidate = mix(accent, target, Double(step) * 0.04)
            if contrast(candidate, background) >= minimum { return candidate }
        }
        return target
    }

    /// 放在這個顏色上面的字：哪個對比高就用哪個（白字或近黑字）。
    static func onColor(_ hex: UInt32) -> UInt32 {
        contrast(hex, 0xFFFFFF) >= contrast(hex, 0x111111) ? 0xFFFFFF : 0x111111
    }
}
