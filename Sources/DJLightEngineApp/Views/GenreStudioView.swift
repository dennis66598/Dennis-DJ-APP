import SwiftUI
import AppKit
import DJLightEngineCore

// MARK: - GENRE STUDIO（DJ Light Engine 2.0 · 音乐风格灯光预设）

/// 把 SwiftUI Color 转成 0xRRGGBB（ColorPicker 用）
func hexFromColor(_ color: Color) -> UInt32 {
    guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return 0xFFFFFF }
    let r = UInt32(round(min(max(ns.redComponent, 0), 1) * 255))
    let g = UInt32(round(min(max(ns.greenComponent, 0), 1) * 255))
    let b = UInt32(round(min(max(ns.blueComponent, 0), 1) * 255))
    return (r << 16) | (g << 8) | b
}

/// Profile 的全局强调色（UI 用）
func genreAccentColor(_ id: GenreID, custom: CustomGenreProfile? = nil) -> Color {
    if id == .custom, let c = custom { return Color(hex: c.accentHex) }
    return Color(hex: id.accentHex)
}

/// 48 像素小型动态预览：用同一套 GenreFieldRenderer 的 GROOVE 预览帧，12 Hz 刷新
struct GenrePreviewStrip: View {
    let profile: GenreProfile
    var ledCount: Int = 48
    var height: CGFloat = 18

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: false)) { ctx in
            let t = Float(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600))
            LedStripPreview(frame: GenreEngine.previewFrame(profile, time: t, ledCount: ledCount))
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

/// 调色板色带（按颜色权重分配宽度）
struct GenrePaletteBar: View {
    let colors: [GenreColor]
    var height: CGFloat = 10

    var body: some View {
        let total = max(colors.reduce(Float(0)) { $0 + max($1.weight, 0.01) }, 0.01)
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, c in
                    Rectangle()
                        .fill(Color(hex: c.hex))
                        .frame(width: geo.size.width * CGFloat(max(c.weight, 0.01) / total))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
        }
        .frame(height: height)
    }
}

struct GenreStudioView: View {
    let model: AppModel
    let revision: Int

    private var genre: GenreEngineSettings { model.config.genre }
    private var autoOn: Bool { model.config.genre.autoLighting }
    private var activeAccent: Color {
        genreAccentColor(model.genreProfileID, custom: genre.activeCustomProfile)
    }

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]
    private let sliderColumns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(GenreID.allCases, id: \.self) { id in
                        genreCard(id)
                    }
                }
                autoLightingBar
                customEditor
            }
            .padding(16)
        }
    }

    // MARK: - 顶部标题

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("GENRE STUDIO")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(Club.warmWhite)
                    Text("DJ LIGHT ENGINE 2.0")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.8)
                        .foregroundStyle(Club.hotRed)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(Club.hotRed.opacity(0.5), lineWidth: 1))
                }
                Text("一个音频分析引擎 + 一个像素渲染引擎 · 7 种音乐风格 Profile + Custom；切换风格不重启、不重连音频和 WLED，颜色与运动参数平滑过渡。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 6) {
                    StatusDot(color: model.blackout ? Club.ember : activeAccent, size: 6)
                    Text(model.blackout ? "BLACKOUT" : model.genreProfileName)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(Club.warmWhite)
                        .lineLimit(1)
                }
                Text("\(model.genreState.code) · \(model.genreStateDetail)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(activeAccent)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(Club.card))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(activeAccent.opacity(0.55), lineWidth: 1))
        }
    }

    // MARK: - 8 张风格卡片

    private func previewProfile(for id: GenreID) -> GenreProfile {
        if id == .custom {
            let c = genre.activeCustomProfile ?? model.customDraft
            return GenreProfiles.custom(c)
        }
        return GenreProfiles.builtIn(id)
    }

    private func previewColors(for id: GenreID) -> [GenreColor] {
        if id == .custom {
            let c = genre.activeCustomProfile ?? model.customDraft
            return c.colors
        }
        return GenreProfiles.colors(for: id)
    }

    private func genreCard(_ id: GenreID) -> some View {
        let active = genre.activeGenre == id
        let profile = previewProfile(for: id)
        let colors = previewColors(for: id)
        let accent = genreAccentColor(id, custom: genre.activeCustomProfile ?? model.customDraft)
        let title = id == .custom ? "CUSTOM · \(profile.displayName)" : id.displayName
        let desc: String = {
            if id == .custom {
                let c = genre.activeCustomProfile ?? model.customDraft
                return "当前自定义：\(c.name) · 模板 \(c.template.displayName) · 亮度 \(Int(c.brightness * 100))%"
            }
            return id.summary
        }()
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(id.code)
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(accent)
                Spacer(minLength: 2)
                if active { Tag(text: "◆ 当前", color: accent) }
            }
            Text(title)
                .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Club.warmWhite)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
            Text(id.keywords)
                .font(.system(size: 7.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Club.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            GenrePaletteBar(colors: colors, height: 10)
            GenrePreviewStrip(profile: profile, height: 18)
            Text(desc)
                .font(.system(size: 10))
                .foregroundStyle(Club.textSecondary)
                .lineSpacing(1)
                .lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 1)
            Button {
                model.applyGenre(id)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: active ? "checkmark.circle.fill" : "play.fill")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(active ? "已应用 · 当前风格" : "一键应用")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.4)
                }
                .foregroundStyle(active ? Club.warmWhite : accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(active ? accent.opacity(0.55) : accent.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(accent.opacity(active ? 0.9 : 0.32), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active
                      ? LinearGradient(colors: [accent.opacity(0.22), Club.cardAlt.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
                      : LinearGradient(colors: [Club.card, Club.card], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(active ? accent.opacity(0.9) : Club.stroke, lineWidth: active ? 1.5 : 1)
        )
    }

    // MARK: - Auto Lighting 条

    private var autoLightingBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AUTO LIGHTING")
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Club.warmWhite)
                Text("开：当前 Profile 自动处理 Groove / Build / Break / Drop · 关：锁定当前段（Tech House 可手动锁定旧场景）· 风格永远由你选择，引擎不用 BPM 猜类型")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Club.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            HStack(spacing: 5) {
                ForEach(GenreState.allCases, id: \.self) { st in
                    let cur = model.genreState == st
                    Text(st.displayName)
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(cur ? Club.warmWhite : Club.textTertiary)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(cur ? activeAccent.opacity(0.65) : Club.cardAlt.opacity(0.7)))
                        .overlay(Capsule().strokeBorder(cur ? activeAccent.opacity(0.9) : Club.stroke, lineWidth: 0.8))
                }
            }
            Button {
                model.setAutoLighting(!autoOn)
            } label: {
                HStack(spacing: 7) {
                    ZStack(alignment: autoOn ? .trailing : .leading) {
                        Capsule().fill(autoOn ? Club.mainRed : Club.off.opacity(0.55)).frame(width: 34, height: 18)
                        Circle().fill(Club.warmWhite).frame(width: 14, height: 14).padding(2)
                    }
                    Text(autoOn ? "ON" : "OFF")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(autoOn ? Club.hotRed : Club.textSecondary)
                        .frame(width: 24, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 11).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(autoOn ? activeAccent.opacity(0.45) : Club.stroke, lineWidth: 1))
    }

    // MARK: - Custom 编辑器

    private var customEditor: some View {
        Card("CUSTOM PROFILE · 自定义颜色与参数", systemImage: "slider.horizontal.3") {
            HStack(alignment: .top, spacing: 18) {
                customLeftColumn
                Rectangle().fill(Club.stroke).frame(width: 1)
                customRightColumn
            }
            savedRow
        }
    }

    private var draftAccent: Color { Color(hex: model.customDraft.accentHex) }

    private func hexBinding(_ kp: WritableKeyPath<CustomGenreProfile, UInt32>) -> Binding<Color> {
        Binding(
            get: { Color(hex: model.customDraft[keyPath: kp]) },
            set: { c in model.customDraft[keyPath: kp] = hexFromColor(c) }
        )
    }

    private var customLeftColumn: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text("名称")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Club.textSecondary)
                    .frame(width: 38, alignment: .leading)
                TextField(
                    "",
                    text: Binding(get: { model.customDraft.name }, set: { model.customDraft.name = $0 }),
                    prompt: Text("例：Crimson Night / Latin Night / Sunset Afro").foregroundStyle(Club.textTertiary)
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Club.warmWhite)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Club.inset))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Club.stroke, lineWidth: 1))
            }
            colorRow("主色", hex: \.primaryHex, ratio: \.primaryRatio, accent: Color(hex: model.customDraft.primaryHex))
            colorRow("辅助色", hex: \.secondaryHex, ratio: \.secondaryRatio, accent: Color(hex: model.customDraft.secondaryHex))
            colorRow("强调色", hex: \.accentHex, ratio: \.accentRatio, accent: draftAccent)
            HStack(spacing: 8) {
                Text("配色预览")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Club.textTertiary)
                    .frame(width: 46, alignment: .leading)
                GenrePaletteBar(colors: model.customDraft.sanitized().colors, height: 9)
                Text("\(hexString(model.customDraft.primaryHex)) · \(hexString(model.customDraft.secondaryHex)) · \(hexString(model.customDraft.accentHex))")
                    .font(.system(size: 8.5, design: .monospaced))
                    .foregroundStyle(Club.textTertiary)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                Text("草稿预览")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Club.textTertiary)
                    .frame(width: 46, alignment: .leading)
                GenrePreviewStrip(profile: GenreProfiles.custom(model.customDraft.sanitized()), height: 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func colorRow(_ title: String, hex: WritableKeyPath<CustomGenreProfile, UInt32>, ratio: WritableKeyPath<CustomGenreProfile, Float>, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Club.textSecondary)
                .frame(width: 38, alignment: .leading)
            ColorPicker("", selection: hexBinding(hex), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 34)
            Text(hexString(model.customDraft[keyPath: hex]))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Club.warmWhite)
                .frame(width: 58, alignment: .leading)
            Slider(value: model.draftBinding(ratio), in: 0...100)
                .tint(accent)
                .controlSize(.small)
            Text(String(format: "%.0f%%", model.customDraft[keyPath: ratio]))
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Club.textSecondary)
                .frame(width: 32, alignment: .trailing)
        }
    }

    private var customRightColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: sliderColumns, spacing: 6) {
                ControlSlider(
                    title: "亮度", valueText: String(format: "%.0f%%", model.customDraft.brightness * 100),
                    binding: model.draftBinding(\.brightness), range: 0.25...1.0, accent: draftAccent
                )
                ControlSlider(
                    title: "流动速度", valueText: String(format: "%.2f×", model.customDraft.flowSpeed),
                    binding: model.draftBinding(\.flowSpeed), range: 0.2...2.5, accent: draftAccent
                )
                ControlSlider(
                    title: "节拍灵敏度", valueText: String(format: "%.2f×", model.customDraft.beatSensitivity),
                    binding: model.draftBinding(\.beatSensitivity), range: 0.3...2.0, accent: draftAccent
                )
                ControlSlider(
                    title: "低频响应", valueText: String(format: "%.2f×", model.customDraft.lowResponse),
                    binding: model.draftBinding(\.lowResponse), range: 0.0...2.0, accent: draftAccent
                )
                ControlSlider(
                    title: "尾迹长度", valueText: String(format: "%.0f%%", model.customDraft.tailLength * 100),
                    binding: model.draftBinding(\.tailLength), range: 0.0...1.0, accent: draftAccent
                )
                ControlSlider(
                    title: "场景过渡时间", valueText: String(format: "%.2f s", model.customDraft.transitionSeconds),
                    binding: model.draftBinding(\.transitionSeconds), range: 0.1...3.0, accent: draftAccent
                )
            }
            HStack(spacing: 5) {
                Text("动态模板")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Club.textTertiary)
                ForEach(GenreID.builtIns, id: \.self) { t in
                    let cur = model.customDraft.template == t
                    Button {
                        model.customDraft.template = t
                    } label: {
                        Text(t.displayName)
                            .font(.system(size: 8.5, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(cur ? Club.warmWhite : Club.textSecondary)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Capsule().fill(cur ? Club.mainRed.opacity(0.85) : Club.cardAlt.opacity(0.75)))
                            .overlay(Capsule().strokeBorder(cur ? Club.hotRed.opacity(0.8) : Club.stroke, lineWidth: 0.8))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                pillButton("保存并应用", icon: "square.and.arrow.down.fill", prominent: true, accent: Club.hotRed) {
                    model.saveCustomDraft()
                }
                pillButton("新建草稿", icon: "plus", accent: Club.textSecondary) {
                    model.newCustomDraft()
                }
                Spacer(minLength: 4)
                Text("保存后写入 config.json，升级软件不丢；亮度/速度/低频响应叠加在所选动态模板之上")
                    .font(.system(size: 9))
                    .foregroundStyle(Club.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var savedRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Rectangle().fill(Club.stroke).frame(height: 1)
            HStack(spacing: 7) {
                Text("已保存的自定义 Profile · \(genre.customProfiles.count)/\(CustomGenreProfile.maxProfiles)")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Club.textTertiary)
                if genre.customProfiles.isEmpty {
                    Text("（还没有：调好颜色和参数后点「保存并应用」，例如 Crimson Night / Latin Night / Sunset Afro / Deep Purple R&B）")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Club.textTertiary)
                        .lineLimit(1)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(genre.customProfiles) { p in
                                savedChip(p)
                            }
                        }
                    }
                }
                Spacer(minLength: 2)
            }
        }
    }

    private func savedChip(_ p: CustomGenreProfile) -> some View {
        let isSelected = genre.activeGenre == .custom && genre.selectedCustomID == p.id
        let isDraft = model.customDraft.id == p.id
        return HStack(spacing: 0) {
            Button {
                model.loadCustomDraft(p.id)
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: 1) {
                        Rectangle().fill(Color(hex: p.primaryHex)).frame(width: 5, height: 11)
                        Rectangle().fill(Color(hex: p.secondaryHex)).frame(width: 5, height: 11)
                        Rectangle().fill(Color(hex: p.accentHex)).frame(width: 5, height: 11)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    Text(p.name)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isSelected ? Club.warmWhite : Club.textPrimary.opacity(0.85))
                        .lineLimit(1)
                    if isSelected {
                        Text("◆").font(.system(size: 6)).foregroundStyle(Club.hotRed)
                    }
                    if isDraft && !isSelected {
                        Text("草稿").font(.system(size: 8)).foregroundStyle(Club.textTertiary)
                    }
                }
                .padding(.leading, 7).padding(.trailing, 5).padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            Button {
                model.deleteCustomProfile(p.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(Club.textTertiary)
                    .padding(.horizontal, 6).padding(.vertical, 5)
            }
            .buttonStyle(.plain)
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Club.mainRed.opacity(0.45) : Club.cardAlt.opacity(0.75)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isSelected ? Club.hotRed.opacity(0.75) : Club.stroke, lineWidth: 1))
    }

    private func pillButton(_ title: String, icon: String? = nil, prominent: Bool = false, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 9, weight: .bold))
                }
                Text(title).font(.system(size: 10.5, weight: .bold))
            }
            .foregroundStyle(prominent ? Club.warmWhite : Club.textPrimary.opacity(0.9))
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(prominent ? Club.mainRed.opacity(0.9) : Club.cardAlt.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(prominent ? Club.hotRed.opacity(0.7) : accent.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
