import SwiftUI

/// 事件頁：同一事件的綜述、進展與時間線（/api/site/stories/:publicId）。
struct StoryDetailView: View {
    @Environment(\.palette) private var palette
    let publicId: String
    @State private var state: LoadState<StoryDetail> = .idle

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                FeedSkeleton(count: 4, timeline: false)
                    .padding(.horizontal, 20).padding(.top, 16)
                    .frame(maxHeight: .infinity, alignment: .top)
            case let .failed(error): ErrorStateView(error: error) { await load() }
            case let .loaded(story): content(story)
            }
        }
        .themedBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareButton(url: AppConfig.webURL(forStory: publicId)) } }
        .task(id: publicId) { await load() }
    }

    private func load() async {
        guard state.value == nil else { return }
        state = .loading
        do { state = .loaded(try await APIClient.shared.story(publicId: publicId)) }
        catch { state = .failed(error) }
    }

    private func content(_ story: StoryDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Badge(text: statusLabel(story.status), tone: story.status == "active" ? .hot : .accent, dot: story.status == "active")
                    Text("\(story.reportCount) 篇報導 · \(story.sourceCount) 個來源")
                        .font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                }
                Text(story.title)
                    .font(.system(size: 26, weight: .black)).lineSpacing(6).tracking(-0.3)
                    .foregroundStyle(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                if let text = story.digest ?? story.summary, !text.isEmpty {
                    Text(text)
                        .font(AppFont.ui(16.5)).lineSpacing(9)
                        .foregroundStyle(palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 18)
                }
                if let latest = story.latest, !latest.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "bolt.fill").font(.system(size: 13)).foregroundStyle(palette.accent).padding(.top, 2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("最新進展").font(AppFont.ui(12, .semibold)).foregroundStyle(palette.accent)
                            Text(latest).font(AppFont.ui(14.5)).lineSpacing(5).foregroundStyle(palette.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 22)
                }
                if !story.developments.isEmpty {
                    sectionTitle("進展", note: "\(story.developments.count) 件")
                    VStack(spacing: 10) {
                        ForEach(story.developments) { fact in
                            NavigationLink(value: Route.item(id: fact.representative.id)) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(fact.title).font(AppFont.ui(15.5, .semibold)).lineSpacing(4).foregroundStyle(palette.text)
                                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                    HStack(spacing: 8) {
                                        SourceLine(source: fact.representative.source.name, at: fact.firstReportAt, relative: true)
                                        if fact.reportCount > 1 {
                                            Text("共 \(fact.reportCount) 篇").font(AppFont.ui(12)).foregroundStyle(palette.accent)
                                        }
                                    }
                                }
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .cardSurface(radius: 12)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                if !story.timeline.isEmpty {
                    sectionTitle("時間線", note: "\(story.timeline.count) 篇")
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(story.timeline.enumerated()), id: \.element.id) { i, report in
                            NavigationLink(value: Route.item(id: report.id)) {
                                timelineRow(report, isLast: i == story.timeline.count - 1)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if !story.topics.isEmpty {
                    sectionTitle("相關主題", note: nil)
                    FlowLayout(spacing: 8) {
                        ForEach(story.topics) { t in
                            NavigationLink(value: Route.topic(slug: t.slug)) { Badge(text: t.name, tone: .accent) }.buttonStyle(.pressable)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
        }
    }

    /// 時間線的一列：左邊一顆節點（精選收錄的用強調色）和往下接的細線。
    private func timelineRow(_ report: StoryReportView, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle().fill(report.selected ? palette.accent : palette.lineStrong)
                    .frame(width: 9, height: 9).padding(.top, 5)
                if !isLast {
                    Rectangle().fill(palette.line).frame(width: 1).frame(maxHeight: .infinity)
                }
            }
            .frame(width: 9)
            VStack(alignment: .leading, spacing: 4) {
                Text(report.title).font(AppFont.ui(14.5, report.selected ? .semibold : .regular)).lineSpacing(4)
                    .foregroundStyle(palette.text).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    SourceLine(source: report.source.name, at: report.publishedAt, relative: true)
                    if report.source.firstParty { Badge(text: "一手", tone: .accent) }
                }
            }
            .padding(.bottom, 16)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }

    private func sectionTitle(_ s: String, note: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(s).font(.system(size: 20, weight: .black)).foregroundStyle(palette.text)
            if let note { Text(note).font(AppFont.ui(12.5)).foregroundStyle(palette.text4) }
            Spacer()
        }
        .padding(.top, 32).padding(.bottom, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.lineStrong).frame(height: 1).padding(.bottom, 6) }
    }

    private func statusLabel(_ s: String) -> String {
        switch s {
        case "active": "進行中"
        case "watching": "觀察中"
        case "settled": "已平息"
        default: s
        }
    }
}
