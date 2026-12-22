import CoreImage.CIFilterBuiltins
import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// 分享圖卡：把一篇文章或一期報紙做成一張圖（標題、重點、QR Code），配色跟著使用者目前的主題。

/// 圖卡上的內容；文章與報紙共用同一個版型。
struct ShareCardContent: Identifiable {
    var kicker: String
    var dateText: String
    var title: String
    var summary: String?
    /// 編號重點（報紙的看點）；有重點時不放摘要。
    var points: [String]
    var source: String
    var score: Int?
    var url: URL

    var id: String { url.absoluteString }

    static func item(_ item: SiteItemDetail) -> ShareCardContent {
        let day = DateText.dayKey(item.publishedAt ?? item.timelineAt)
        return ShareCardContent(kicker: "AI 導讀", dateText: "\(DateText.monthDay(day)) \(DateText.weekday(day))",
                                title: item.title, summary: item.summary, points: [], source: item.source.name,
                                score: item.score, url: AppConfig.webURL(forItem: item.id))
    }

    static func report(_ report: ReportDetail, kind: ReportKind) -> ShareCardContent {
        let lead = leadStoryOf(report)
        let leadKey = lead.map(citationKey)
        let points = report.highlights
            .filter { $0.available && citationKey($0) != leadKey }
            .prefix(3).map(\.title)
        let summary = points.isEmpty ? (report.lead?.leadParagraph ?? lead?.summary ?? report.overview) : nil
        return ShareCardContent(kicker: "本期頭條", dateText: reportPeriodText(kind: kind, key: report.key),
                                title: report.lead?.title ?? lead?.title ?? report.title, summary: summary,
                                points: Array(points), source: "AI \(kind.name) · 第 \(report.issueNumber) 期",
                                score: nil, url: AppConfig.webURL(forReport: kind.rawValue, key: report.key))
    }
}

/// 圖卡本體：固定寬 360pt，以 3 倍輸出成 1080px 寬的圖。色票由外面傳入，不讀環境（離屏繪製時沒有環境）。
struct ShareCardView: View {
    let content: ShareCardContent
    let palette: AppTheme.Palette
    let style: ThemeStyle
    let qr: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(palette.accent).frame(height: 6)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Rectangle().fill(palette.accent).frame(width: 16, height: 2)
                        Text(AppCopy.siteName).font(.system(size: 12, weight: .bold)).tracking(3).foregroundStyle(palette.accent)
                    }
                    Spacer(minLength: 8)
                    Text(content.dateText).font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.text4)
                }

                Text(content.kicker)
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.text4)
                    .padding(.top, 26)
                Text(content.title)
                    .font(.system(size: 25, weight: .black)).lineSpacing(6).tracking(-0.3)
                    .foregroundStyle(palette.text)
                    .lineLimit(5).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                if let summary = content.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 14.5)).lineSpacing(7)
                        .foregroundStyle(palette.text2)
                        .lineLimit(8).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 18)
                }

                if !content.points.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(content.points.enumerated()), id: \.offset) { i, point in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(i + 1)").font(.system(size: 19, weight: .black)).monospacedDigit().foregroundStyle(palette.accent)
                                Text(point).font(.system(size: 14.5, weight: .semibold)).lineSpacing(4).foregroundStyle(palette.text)
                                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 20)
                }

                Rectangle().fill(palette.line).frame(height: 1).padding(.top, 26)
                footer.padding(.top, 16)
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 22)
        }
        .frame(width: 360)
        .background {
            ZStack {
                palette.surface
                if style.backdrop == .grid {
                    GridLines(spacing: 20).stroke(palette.accent.opacity(0.09), lineWidth: 0.5)
                }
                RadialGradient(colors: [palette.accent.opacity(0.13), palette.accent.opacity(0)],
                               center: .topTrailing, startRadius: 0, endRadius: 320)
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 14) {
            if let qr {
                Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 60, height: 60)
                    .padding(6)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(content.source).font(.system(size: 13, weight: .bold)).foregroundStyle(palette.text).lineLimit(1)
                    if let score = content.score {
                        Text("AI 評分 \(score)")
                            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(score >= 85 ? palette.hot : palette.accent)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(score >= 85 ? palette.hotSoft : palette.accentSoft, in: Capsule())
                    }
                }
                Text("掃碼看全文與原文連結").font(.system(size: 11.5)).foregroundStyle(palette.text4)
                Text(content.url.host ?? "aihot.dayacre.com")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accent)
            }
            Spacer(minLength: 0)
        }
    }
}

enum ShareCardRenderer {
    /// 把圖卡畫成圖（1080px 寬）。
    @MainActor
    static func image(_ content: ShareCardContent, palette: AppTheme.Palette, style: ThemeStyle) -> UIImage? {
        let qr = qrCode(content.url.absoluteString)
        let renderer = ImageRenderer(content: ShareCardView(content: content, palette: palette, style: style, qr: qr))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 黑白 QR Code（不跟主題上色，確保掃得到）。
    static func qrCode(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// 交給系統分享面板的圖檔（PNG）。
struct ShareCardImage: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (card: ShareCardImage) in
            guard let data = card.image.pngData() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName("日耕圖卡.png")
    }
}

/// 分享圖卡頁：先看到成品，再決定分享圖卡或只分享連結。
struct ShareCardSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.themeStyle) private var style
    @Environment(\.dismiss) private var dismiss
    let content: ShareCardContent
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Group {
                        if let image {
                            Image(uiImage: image).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
                                .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
                                .accessibilityLabel("圖卡預覽：\(content.title)")
                        } else {
                            ProgressView().frame(maxWidth: .infinity).frame(height: 320)
                        }
                    }
                    .padding(.horizontal, 8)
                    Text("圖卡配色跟著目前的主題，換主題就換一種風格。")
                        .font(AppFont.ui(12.5)).lineSpacing(4).foregroundStyle(palette.text4)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("分享圖卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
        .sheetChrome()
        .task {
            image = await MainActor.run { ShareCardRenderer.image(content, palette: palette, style: style) }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let image {
                ShareLink(item: ShareCardImage(image: image),
                          preview: SharePreview(content.title, image: Image(uiImage: image))) {
                    Label("分享圖卡", systemImage: "square.and.arrow.up")
                        .font(AppFont.ui(16, .semibold))
                        .foregroundStyle(palette.accentContrast)
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .background(palette.accent, in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
            ShareLink(item: content.url) {
                Text("只分享連結")
                    .font(AppFont.ui(15, .medium))
                    .foregroundStyle(palette.text2)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
        .background(palette.background)
    }
}
