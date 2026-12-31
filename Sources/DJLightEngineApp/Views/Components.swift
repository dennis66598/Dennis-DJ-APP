import SwiftUI
import DJLightEngineCore

// MARK: - 通用卡片（DARK CRIMSON CLUB）

struct Card<Content: View>: View {
    private let title: String?
    private let systemImage: String?
    private let content: () -> Content

    init(_ title: String? = nil, systemImage: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Club.hotRed)
                        .frame(width: 3, height: 11)
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Club.hotRed.opacity(0.85))
                    }
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(Club.textSecondary)
                        .textCase(.uppercase)
                }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Club.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Club.stroke, lineWidth: 1)
        )
    }
}

// MARK: - 指标块

struct MetricTile: View {
    let title: String
    let value: String
    var unit: String = ""
    var footnote: String? = nil
    var accent: Color = Club.hotRed

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Club.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !unit.isEmpty {
                    Text(unit).font(.caption).foregroundStyle(Club.textSecondary)
                }
            }
            if let footnote {
                Text(footnote).font(.caption2).foregroundStyle(Club.textSecondary).lineLimit(2)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Club.cardAlt.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Club.stroke, lineWidth: 1)
        )
    }
}

// MARK: - 水平能量条

struct BarMeter: View {
    let value: Float
    var color: Color = Club.hotRed
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(Color.white.opacity(0.06))
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.45), color],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, min(1, CGFloat(value))) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

// MARK: - 键值行

struct KeyValueRow: View {
    let key: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(key).foregroundStyle(Club.textSecondary).frame(width: 140, alignment: .leading)
            Text(value).foregroundStyle(Club.textPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}

// MARK: - 颜色工具

func rgbColor(_ c: RGB) -> Color {
    Color(
        red: Double(min(max(c.r, 0), 1)),
        green: Double(min(max(c.g, 0), 1)),
        blue: Double(min(max(c.b, 0), 1))
    )
}

func captureStateColor(_ state: CaptureState) -> Color {
    switch state {
    case .receivingMusic:
        return Club.hotRed
    case .connectedSilent:
        return Club.warmWhite
    case .requestingPermission, .connecting, .discovered, .reconnecting, .audioInterrupted:
        return Club.ember
    case .captureFailed:
        return Club.neonPink
    case .rekordboxNotRunning, .waitingForRekordbox:
        return Club.off
    }
}

// MARK: - LED 预览

struct LedStripPreview: View {
    let frame: [RGB]
    var height: CGFloat = 46

    var body: some View {
        Canvas { ctx, size in
            // 背景：暗红柔光底
            let bg = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8)
            ctx.fill(bg, with: .color(Color(hex: 0x050304)))
            guard !frame.isEmpty else { return }
            let n = frame.count
            let gap: CGFloat = n > 64 ? 1.0 : 2.0
            let w = max(1, (size.width - gap * CGFloat(n - 1)) / CGFloat(n))
            // 整条灯带的环境光晕
            var glow = Path()
            glow.addRect(CGRect(x: 0, y: size.height * 0.42, width: size.width, height: size.height * 0.16))
            ctx.fill(glow, with: .linearGradient(
                Gradient(colors: [Color(hex: 0x470009).opacity(0.0), Color(hex: 0xB30C25).opacity(0.28), Color(hex: 0x470009).opacity(0.0)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: 0)
            ))
            for (i, c) in frame.enumerated() {
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: 0, width: w, height: size.height)
                ctx.fill(
                    Path(roundedRect: rect, cornerRadius: min(w / 2, 4)),
                    with: .color(rgbColor(c))
                )
            }
        }
        .frame(height: height)
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0x050304))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Club.stroke, lineWidth: 1)
        )
    }
}

// MARK: - 能量历史曲线

struct EnergySparkline: View {
    let history: [Float]

    var body: some View {
        Canvas { ctx, size in
            for i in 1..<4 {
                let y = size.height * CGFloat(i) / 4
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(line, with: .color(Color.white.opacity(0.05)), lineWidth: 1)
            }
            guard history.count > 1 else { return }
            let n = history.count
            var path = Path()
            var fill = Path()
            fill.move(to: CGPoint(x: 0, y: size.height))
            for (i, v) in history.enumerated() {
                let x = size.width * CGFloat(i) / CGFloat(n - 1)
                let y = size.height * (1 - CGFloat(min(max(v, 0), 1)))
                if i == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                fill.addLine(to: CGPoint(x: x, y: y))
            }
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(
                Gradient(colors: [Club.hotRed.opacity(0.30), Club.deepRed.opacity(0.03)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))
            ctx.stroke(path, with: .color(Club.hotRed), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }
        .frame(height: 70)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Club.inset))
    }
}

// MARK: - 实时音乐分析波形（镜像频谱条 + 渐变）

struct WaveformView: View {
    let spectrum: [Float]
    var height: CGFloat = 120

    var body: some View {
        Canvas { ctx, size in
            let bg = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8)
            ctx.fill(bg, with: .color(Club.inset))
            // 中线与网格
            var mid = Path()
            mid.move(to: CGPoint(x: 0, y: size.height / 2))
            mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            ctx.stroke(mid, with: .color(Color.white.opacity(0.05)), lineWidth: 1)
            guard !spectrum.isEmpty else { return }
            let bins = spectrum
            let n = bins.count
            let gap: CGFloat = 2
            let w = max(1, (size.width - gap * CGFloat(n - 1)) / CGFloat(n))
            for (i, raw) in bins.enumerated() {
                let v = CGFloat(min(max(raw, 0), 1))
                let h = max(2, v * (size.height / 2 - 4))
                let x = CGFloat(i) * (w + gap)
                let top = CGRect(x: x, y: size.height / 2 - h, width: w, height: h)
                let bottom = CGRect(x: x, y: size.height / 2, width: w, height: h)
                // 低频深红 → 高频炽红/橙
                let t = Double(i) / Double(max(n - 1, 1))
                let color = waveTint(t)
                let alpha = 0.55 + 0.45 * Double(v)
                ctx.fill(Path(roundedRect: top, cornerRadius: 1.2), with: .color(color.opacity(alpha)))
                ctx.fill(Path(roundedRect: bottom, cornerRadius: 1.2), with: .color(color.opacity(alpha * 0.55)))
            }
        }
        .frame(height: height)
    }

    /// 0=深红 → 0.55=炽红 → 1=炽橙
    private func waveTint(_ t: Double) -> Color {
        let a: (Double, Double, Double) = (0x78, 0x00, 0x14)
        let b: (Double, Double, Double) = (0xFF, 0x17, 0x37)
        let c: (Double, Double, Double) = (0xFF, 0x56, 0x2B)
        func mix(_ x: (Double, Double, Double), _ y: (Double, Double, Double), _ k: Double) -> (Double, Double, Double) {
            (x.0 + (y.0 - x.0) * k, x.1 + (y.1 - x.1) * k, x.2 + (y.2 - x.2) * k)
        }
        let r: (Double, Double, Double)
        if t < 0.55 {
            r = mix(a, b, t / 0.55)
        } else {
            r = mix(b, c, (t - 0.55) / 0.45)
        }
        return Color(red: r.0 / 255, green: r.1 / 255, blue: r.2 / 255)
    }
}

// MARK: - 节拍点

struct BeatDots: View {
    let barPhase: Int
    let phase: Double
    let active: Bool

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .fill(dotColor(i))
                    .frame(width: i == 0 ? 11 : 9, height: i == 0 ? 11 : 9)
                    .overlay(Circle().stroke(Club.warmWhite.opacity(0.12), lineWidth: 1))
            }
        }
        .animation(.easeOut(duration: 0.12), value: barPhase)
    }

    private func dotColor(_ i: Int) -> Color {
        guard active else { return Club.warmWhite.opacity(0.10) }
        if i == barPhase {
            return i == 0 ? Club.ember : Club.hotRed
        }
        return Club.warmWhite.opacity(0.16)
    }
}

// MARK: - 小标签

struct Tag: View {
    let text: String
    var color: Color = Club.hotRed

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.4)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
            .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.8))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

// MARK: - 状态点

struct StatusDot: View {
    let color: Color
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().fill(color.opacity(0.25)).frame(width: size * 2, height: size * 2))
    }
}

// MARK: - 右侧参数滑杆

struct ControlSlider: View {
    let title: String
    let valueText: String
    let binding: Binding<Float>
    let range: ClosedRange<Float>
    var accent: Color = Club.hotRed

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Club.textSecondary)
                Spacer(minLength: 4)
                Text(valueText)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Club.warmWhite)
            }
            Slider(value: binding, in: range)
                .tint(accent)
                .controlSize(.small)
        }
    }
}

// MARK: - 日志行

struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Self.timeFormatter.string(from: entry.time))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Club.textTertiary)
            Circle().fill(levelColor).frame(width: 6, height: 6).offset(y: -1)
            Text(entry.message)
                .font(.callout)
                .foregroundStyle(Club.textPrimary.opacity(0.88))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var levelColor: Color {
        switch entry.level {
        case .info: return Club.textSecondary
        case .success: return Club.hotRed
        case .warning: return Club.ember
        case .error: return Club.neonPink
        }
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}
