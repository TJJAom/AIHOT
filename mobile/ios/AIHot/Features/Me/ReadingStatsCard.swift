import SwiftUI

/// 閱讀足跡：連續天數、最近七天、累計，以及最近七天每天讀幾篇的長條。
struct ReadingStatsCard: View {
    @Environment(\.palette) private var palette
    @Environment(ReadStore.self) private var readStore
    @State private var grown = false

    var body: some View {
        let today = DateText.todayKey
        let days = ReadingMath.lastDays(7, daily: readStore.daily, today: today)
        let peak = max(1, days.map(\.count).max() ?? 1)
        let top = ReadingMath.topCategories(readStore.categories, limit: 3)

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Kicker(text: "閱讀足跡")
                Spacer()
                if readStore.streak >= 2 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.system(size: 11))
                        Text("連續 \(readStore.streak) 天")
                    }
                    .font(AppFont.ui(12, .semibold)).foregroundStyle(palette.hot)
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(palette.hotSoft, in: Capsule())
                }
            }

            HStack(alignment: .top, spacing: 0) {
                stat("\(days.last?.count ?? 0)", unit: "篇", label: "今天")
                Rectangle().fill(palette.line).frame(width: 1, height: 38)
                stat("\(readStore.weekCount)", unit: "篇", label: "最近七天").padding(.leading, 16)
                Rectangle().fill(palette.line).frame(width: 1, height: 38)
                stat("\(readStore.total)", unit: "篇", label: "累計讀過").padding(.leading, 16)
            }

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(days, id: \.day) { entry in
                    VStack(spacing: 6) {
                        Text(entry.count > 0 ? "\(entry.count)" : " ")
                            .font(AppFont.mono(10.5, .semibold))
                            .foregroundStyle(entry.day == today ? palette.accent : palette.text4)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(barColor(entry.count, isToday: entry.day == today))
                            .frame(height: barHeight(entry.count, peak: peak))
                        Text(entry.day == today ? "今天" : DateText.weekdayShort(entry.day).replacingOccurrences(of: "週", with: ""))
                            .font(AppFont.ui(10.5, entry.day == today ? .semibold : .regular))
                            .foregroundStyle(entry.day == today ? palette.accent : palette.text4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("最近七天共讀了 \(readStore.weekCount) 篇")

            if readStore.total == 0 {
                Text("打開任何一篇文章，就會開始記錄。").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
            } else if !top.isEmpty {
                HStack(spacing: 6) {
                    Text("最常讀").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                    ForEach(top, id: \.key) { entry in
                        Badge(text: "\(Category.label(for: entry.key) ?? entry.key) \(entry.count)", tone: .accent)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RadialGradient(colors: [palette.accentSoft, palette.accent.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: 280)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .cardSurface(radius: 16)
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) { grown = true } }
    }

    private func barColor(_ count: Int, isToday: Bool) -> Color {
        if count == 0 { return palette.sunk }
        return isToday ? palette.accent : palette.accent.opacity(0.45)
    }

    /// 長條高度：最多的那天 56pt，其他依比例；出現時由矮長高。
    private func barHeight(_ count: Int, peak: Int) -> CGFloat {
        if count == 0 { return 4 }
        let full = 56 * CGFloat(count) / CGFloat(max(1, peak))
        return max(8, grown ? full : full * 0.1)
    }

    private func stat(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 28, weight: .black)).monospacedDigit().foregroundStyle(palette.text)
                    .contentTransition(.numericText())
                Text(unit).font(AppFont.ui(12)).foregroundStyle(palette.text4)
            }
            Text(label).font(AppFont.ui(12)).foregroundStyle(palette.text4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
