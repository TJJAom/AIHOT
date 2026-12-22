import SwiftUI

/// 我的 → 主題：最上面是自訂主題，下面依「跟隨系統／淺色／深色」分組列出內建主題。
struct ThemePickerView: View {
    @Environment(\.palette) private var palette
    @Environment(ThemeStore.self) private var themeStore

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]
    private static let groups: [(title: String, note: String, appearance: AppTheme.Appearance)] = [
        (title: "跟隨系統", note: "白天淺色、晚上深色，跟著 iPhone 的外觀切換。", appearance: .system),
        (title: "淺色", note: "不管系統設定，固定用淺色。", appearance: .light),
        (title: "深色", note: "不管系統設定，固定用深色。", appearance: .dark),
    ]

    var body: some View {
        ScrollViewReader { proxy in
            content
            #if DEBUG
                .task {
                    guard let anchor = DebugScreen.anchor else { return }
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(anchor, anchor: .top)
                }
            #endif
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                CustomThemeSection()
                ForEach(Self.groups, id: \.title) { group in
                    let themes = AppTheme.themes(group.appearance)
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(group.title).font(AppFont.ui(18, .bold)).foregroundStyle(palette.text)
                                Text("\(themes.count) 套").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                            }
                            Text(group.note).font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(themes) { theme in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.25)) { themeStore.themeID = theme.id }
                                } label: {
                                    ThemePreviewCard(theme: theme, selected: theme.id == themeStore.themeID)
                                }
                                .buttonStyle(CardPressStyle())
                                .accessibilityLabel("主題 \(theme.name)\(theme.id == themeStore.themeID ? "，使用中" : "")")
                            }
                        }
                    }
                    .id("group-\(group.appearance.rawValue)")
                }
            }
            .padding(16)
        }
        .themedBackground()
        .navigationTitle("主題（\(AppTheme.all.count) 套）")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: themeStore.themeID)
    }
}

/// 以該主題自己的色票畫一張迷你頁面預覽，不受目前主題影響。跟隨系統的主題左半淺色、右半深色。
struct ThemePreviewCard: View {
    @Environment(\.palette) private var current
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            preview
                .frame(height: 118)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(current.line, lineWidth: 1))
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(theme.name).font(AppFont.ui(14, .semibold)).foregroundStyle(current.text).lineLimit(1)
                    Text(theme.blurb).font(AppFont.ui(11.5)).lineSpacing(2).foregroundStyle(current.text4)
                        .lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(selected ? current.accent : current.lineStrong)
            }
        }
        .padding(10)
        .background(current.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(selected ? current.accent : current.line, lineWidth: selected ? 2 : 1))
    }

    @ViewBuilder private var preview: some View {
        if theme.appearance == .system {
            HStack(spacing: 0) {
                ThemeMiniPage(palette: theme.light)
                ThemeMiniPage(palette: theme.dark)
            }
        } else {
            ThemeMiniPage(palette: theme.appearance == .dark ? theme.dark : theme.light)
        }
    }
}

/// 用指定色票畫的迷你頁面：分類藥丸列，下面兩張帶時間軸節點的卡片。
struct ThemeMiniPage: View {
    let palette: AppTheme.Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Capsule().fill(palette.surface).frame(width: 24, height: 9)
                    .overlay(Capsule().strokeBorder(palette.lineStrong, lineWidth: 0.5))
                Capsule().fill(palette.sunk).frame(width: 16, height: 9)
                Capsule().fill(palette.sunk).frame(width: 16, height: 9)
            }
            miniCard(title: 0.9, hot: true)
            miniCard(title: 0.65, hot: false)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.background)
    }

    private func miniCard(title: CGFloat, hot: Bool) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Circle().fill(palette.accent).frame(width: 5, height: 5).padding(.top, 7)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Capsule().fill(palette.text4).frame(width: 20, height: 3)
                    Spacer(minLength: 0)
                    Capsule().fill(hot ? palette.hot : palette.accent).frame(width: 11, height: 6)
                }
                Capsule().fill(palette.text).frame(height: 5).frame(maxWidth: .infinity, alignment: .leading)
                    .scaleEffect(x: title, y: 1, anchor: .leading)
                Capsule().fill(palette.text3).frame(height: 3).frame(maxWidth: .infinity, alignment: .leading)
                    .scaleEffect(x: title * 0.75, y: 1, anchor: .leading)
            }
            .padding(6)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(palette.line, lineWidth: 0.5))
        }
    }
}

/// 自訂主題：挑底色、挑強調色（預設色票或系統選色器），改了就立刻套用。
private struct CustomThemeSection: View {
    @Environment(\.palette) private var palette
    @Environment(ThemeStore.self) private var themeStore

    private static let presets: [UInt32] = [
        0x176B75, 0x1E6FB8, 0x3F4BC4, 0x6741B5, 0xA8327E, 0xC2255C,
        0xB3121D, 0xD9530A, 0xF0B429, 0x587A12, 0x0B7A53, 0x4B5B6E,
    ]
    private let swatchColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        let active = themeStore.themeID == AppTheme.customID
        let custom = themeStore.customTheme
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ThemeMiniPage(palette: custom.light)
                    .frame(width: 128, height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "自訂主題")
                    Text("自己挑底色和強調色，調到順眼為止。")
                        .font(AppFont.ui(13)).lineSpacing(4).foregroundStyle(palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if active {
                        Label("使用中", systemImage: "checkmark.circle.fill")
                            .font(AppFont.ui(13, .semibold)).foregroundStyle(palette.accent)
                    } else {
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { themeStore.themeID = AppTheme.customID }
                        } label: {
                            Text("套用").font(AppFont.ui(13.5, .semibold)).foregroundStyle(palette.accentContrast)
                                .padding(.horizontal, 18).frame(height: 32)
                                .background(palette.accent, in: Capsule())
                        }
                        .buttonStyle(CardPressStyle())
                    }
                }
                .frame(height: 118, alignment: .topLeading)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("底色").font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text3)
                PillTabs(items: AppTheme.CustomBase.allCases.map { ($0, $0.label) }, selected: baseBinding, fill: true, size: 34)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("強調色").font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text3)
                LazyVGrid(columns: swatchColumns, spacing: 10) {
                    ForEach(Self.presets, id: \.self) { hex in
                        Button { choose(hex) } label: { swatch(hex, selected: themeStore.customAccent == hex) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("強調色 \(String(format: "#%06X", hex))")
                    }
                }
                ColorPicker(selection: colorBinding, supportsOpacity: false) {
                    Text("其他顏色").font(AppFont.ui(14.5)).foregroundStyle(palette.text)
                }
                Toggle(isOn: tintBinding) {
                    Text("底色染一點強調色").font(AppFont.ui(14.5)).foregroundStyle(palette.text)
                }
                .tint(palette.accent)
            }
        }
        .padding(14)
        .cardSurface(palette, radius: 16)
    }

    private func swatch(_ hex: UInt32, selected: Bool) -> some View {
        Circle().fill(Color(hex: hex))
            .frame(width: 34, height: 34)
            .overlay(Circle().strokeBorder(palette.surface, lineWidth: selected ? 3 : 0).padding(3))
            .overlay(Circle().strokeBorder(selected ? Color(hex: hex) : palette.lineStrong, lineWidth: selected ? 2 : 1))
            .frame(maxWidth: .infinity)
    }

    /// 動了任何一項就直接切到自訂主題，改什麼馬上看得到。
    private func choose(_ hex: UInt32) {
        withAnimation(.easeInOut(duration: 0.25)) {
            themeStore.customAccent = hex
            themeStore.themeID = AppTheme.customID
        }
    }

    private var baseBinding: Binding<AppTheme.CustomBase> {
        Binding(get: { themeStore.customBase }, set: { base in
            withAnimation(.easeInOut(duration: 0.25)) {
                themeStore.customBase = base
                themeStore.themeID = AppTheme.customID
            }
        })
    }

    private var colorBinding: Binding<Color> {
        Binding(get: { Color(hex: themeStore.customAccent) }, set: { color in
            themeStore.customAccent = color.rgbHex
            themeStore.themeID = AppTheme.customID
        })
    }

    private var tintBinding: Binding<Bool> {
        Binding(get: { themeStore.customTinted }, set: { on in
            withAnimation(.easeInOut(duration: 0.25)) {
                themeStore.customTinted = on
                themeStore.themeID = AppTheme.customID
            }
        })
    }
}
