import SwiftUI

/// 我的 → 主題：上面切深淺色，接著是自訂主題，下面分組列出內建主題。
struct ThemePickerView: View {
    @Environment(\.palette) private var palette
    @Environment(ThemeStore.self) private var themeStore

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        @Bindable var store = themeStore
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("深淺色").font(AppFont.ui(18, .bold)).foregroundStyle(palette.text)
                    PillTabs(items: AppearanceMode.allCases.map { ($0, $0.title) }, selected: $store.appearance, fill: true, size: 38)
                    Text("有淺有深的主題（預覽斜切成兩半）照這裡切換；標著「深色」或「淺色」的主題固定用那一種。")
                        .font(AppFont.ui(12)).lineSpacing(3).foregroundStyle(palette.text4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                CustomThemeSection()
                ForEach(AppTheme.Group.allCases) { group in
                    let themes = AppTheme.themes(in: group)
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(group.title).font(AppFont.ui(18, .bold)).foregroundStyle(palette.text)
                                Text("\(themes.count) 套").font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                            }
                            Text(group.blurb).font(AppFont.ui(12.5)).foregroundStyle(palette.text4)
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(themes) { theme in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.25)) { themeStore.themeID = theme.id }
                                } label: {
                                    ThemePreviewCard(theme: theme, selected: theme.id == themeStore.themeID)
                                }
                                .buttonStyle(.pressable)
                                .accessibilityLabel("\(theme.name)，\(theme.blurb)")
                                .accessibilityAddTraits(theme.id == themeStore.themeID ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            .padding(16).padding(.bottom, 16)
        }
        .themedBackground()
        .navigationTitle("主題（\(AppTheme.all.count) 套）")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: themeStore.themeID)
    }
}

/// 一個主題的預覽卡：上面是用它自己的色票畫的迷你頁面，下面是名稱與一句說明。有淺有深的主題斜切一半各畫一種。
struct ThemePreviewCard: View {
    @Environment(\.palette) private var current
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            ZStack {
                if let light = theme.light, let dark = theme.dark {
                    ThemeMiniPage(palette: light, style: theme.style)
                    ThemeMiniPage(palette: dark, style: theme.style).clipShape(DiagonalHalf())
                } else {
                    ThemeMiniPage(palette: theme.palette(for: .light, mode: .system), style: theme.style)
                }
            }
            .frame(height: 116)
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? current.accent : current.line, lineWidth: selected ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(current.accentContrast, current.accent)
                        .padding(7)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(theme.name).font(AppFont.ui(14.5, .semibold)).foregroundStyle(current.text).lineLimit(1)
                    if !theme.supportsBoth {
                        Text(theme.light == nil ? "深色" : "淺色")
                            .font(AppFont.ui(10.5, .medium)).foregroundStyle(current.text3)
                            .padding(.horizontal, 6).frame(height: 17)
                            .background(current.sunk, in: Capsule())
                    }
                }
                Text(theme.blurb)
                    .font(AppFont.ui(11.5)).lineSpacing(2).foregroundStyle(current.text4)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: 16)
    }
}

/// 右下半邊（斜切）：有淺有深的主題，左上畫淺色、右下畫深色。
private struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.62, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 用指定色票畫的迷你頁面：背景（含主題自己的網格或光暈）、藥丸列，下面兩張帶時間軸節點的卡片。
struct ThemeMiniPage: View {
    let palette: AppTheme.Palette
    let style: ThemeStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Capsule().fill(palette.accent).frame(width: 24, height: 9)
                Capsule().fill(palette.sunk).frame(width: 16, height: 9)
                Capsule().fill(palette.sunk).frame(width: 16, height: 9)
            }
            miniCard(title: 0.9, category: Category.allCases[0], hot: true)
            miniCard(title: 0.65, category: Category.allCases[1], hot: false)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { backdrop }
    }

    private var backdrop: some View {
        ZStack {
            palette.background
            switch style.backdrop {
            case .plain:
                EmptyView()
            case .grid:
                GridLines(spacing: 9).stroke(palette.accent.opacity(0.14), lineWidth: 0.5)
            case .glow:
                RadialGradient(colors: [palette.accent.opacity(0.3), palette.accent.opacity(0)], center: .top, startRadius: 0, endRadius: 110)
            }
        }
    }

    private func miniCard(title: CGFloat, category: Category, hot: Bool) -> some View {
        let tint = category.tint(palette, monochrome: style.monochrome)
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return HStack(alignment: .top, spacing: 5) {
            Circle().fill(tint).frame(width: 5, height: 5).padding(.top, 7)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Capsule().fill(tint).frame(width: 14, height: 4)
                    Capsule().fill(palette.text4).frame(width: 18, height: 3)
                    Spacer(minLength: 0)
                    Circle().stroke(hot ? palette.hot : palette.accent, lineWidth: 1.5).frame(width: 7, height: 7)
                }
                Capsule().fill(palette.text).frame(height: 5).frame(maxWidth: .infinity, alignment: .leading)
                    .scaleEffect(x: title, y: 1, anchor: .leading)
                Capsule().fill(palette.text3).frame(height: 3).frame(maxWidth: .infinity, alignment: .leading)
                    .scaleEffect(x: title * 0.75, y: 1, anchor: .leading)
            }
            .padding(6)
            .background {
                shape.fill(palette.surface)
                    .shadow(color: style.card == .elevated ? .black.opacity(palette.isDark ? 0.4 : 0.12) : .clear, radius: 3, y: 2)
            }
            .overlay(shape.strokeBorder(style.card == .glow ? palette.accent.opacity(0.55) : palette.line,
                                        lineWidth: style.card == .glow ? 1 : 0.5))
        }
    }
}

/// 自訂主題：挑底色、挑強調色（預設色票或系統選色器）、要不要染色與發光，改了就立刻套用。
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
                ThemeMiniPage(palette: custom.palette(for: .light, mode: .system), style: custom.style)
                    .frame(width: 128, height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 8) {
                    Text("自訂主題").font(AppFont.ui(18, .bold)).foregroundStyle(palette.text)
                    Text("自己挑底色和強調色，改了馬上套用。")
                        .font(AppFont.ui(12.5)).lineSpacing(3).foregroundStyle(palette.text4)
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
                        .buttonStyle(.pressable)
                    }
                }
                .frame(height: 118, alignment: .topLeading)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("底色").font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text3)
                PillTabs(items: AppTheme.CustomBase.allCases.map { ($0, $0.label) }, selected: applying(\.customBase), fill: true, size: 34)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("強調色").font(AppFont.ui(12.5, .semibold)).foregroundStyle(palette.text3)
                LazyVGrid(columns: swatchColumns, spacing: 10) {
                    ForEach(Self.presets, id: \.self) { hex in
                        let selected = themeStore.customAccent == hex
                        Button { applying(\.customAccent).wrappedValue = hex } label: { swatch(hex, selected: selected) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("強調色 \(String(format: "#%06X", hex))")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                ColorPicker(selection: colorBinding, supportsOpacity: false) {
                    Text("其他顏色").font(AppFont.ui(14.5)).foregroundStyle(palette.text)
                }
                Toggle(isOn: applying(\.customTinted)) {
                    Text("底色染一點強調色").font(AppFont.ui(14.5)).foregroundStyle(palette.text)
                }
                Toggle(isOn: applying(\.customGlow)) {
                    Text("卡片發光").font(AppFont.ui(14.5)).foregroundStyle(palette.text)
                }
            }
            .tint(palette.accent)
        }
        .padding(14)
        .cardSurface(radius: 16)
    }

    private func swatch(_ hex: UInt32, selected: Bool) -> some View {
        Circle().fill(Color(hex: hex))
            .frame(width: 34, height: 34)
            .overlay(Circle().strokeBorder(palette.surface, lineWidth: selected ? 3 : 0).padding(3))
            .overlay(Circle().strokeBorder(selected ? Color(hex: hex) : palette.lineStrong, lineWidth: selected ? 2 : 1))
            .frame(maxWidth: .infinity)
    }

    /// 自訂主題的一項設定：動了就直接切到自訂主題，改什麼馬上看得到。
    private func applying<Value>(_ key: ReferenceWritableKeyPath<ThemeStore, Value>) -> Binding<Value> {
        Binding(get: { themeStore[keyPath: key] }, set: { value in
            withAnimation(.easeInOut(duration: 0.25)) {
                themeStore[keyPath: key] = value
                themeStore.themeID = AppTheme.customID
            }
        })
    }

    /// 系統選色器拖動時會連續改值，不加動畫才跟手。
    private var colorBinding: Binding<Color> {
        Binding(get: { Color(hex: themeStore.customAccent) }, set: { color in
            themeStore.customAccent = color.rgbHex
            themeStore.themeID = AppTheme.customID
        })
    }
}
