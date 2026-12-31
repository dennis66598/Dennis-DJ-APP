import SwiftUI
import DJLightEngineCore

struct AnalysisView: View {
    let model: AppModel
    /// 由 RootView 传入的刷新令牌：让视图值随模型变化而不同，触发 SwiftUI 重新求值
    let revision: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("音频分析").font(.title2.bold())
                    Text("本地 vDSP：2048 点 FFT / 512 hop（约 93.75 帧/秒 @48kHz），全部实时计算，不调用云端。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .top, spacing: 12) {
                    manualBeatCard
                    sectionStateCard
                }

                spectrumCard

                HStack(alignment: .top, spacing: 12) {
                    bandConfigCard
                    beatConfigCard
                }

                Text("说明：实时音频只能判断已经出现的变化；Build Up / Drop 由响度斜率、低频密度与高频能量等实时特征推断，属于“检测已发生的段落变化”，不是对未播放内容的预测。若需要提前预判高潮，需要后续接入 Rekordbox 曲目预分析或波形数据。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    // MARK: - 节拍与手动 BPM

    private var manualBeatCard: some View {
        Card("BPM 与节拍", systemImage: "metronome") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(model.bpm > 0 ? String(format: "%.1f", model.bpm) : "--")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("BPM").foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("置信度 \(Int(model.beatConfidence * 100))%")
                    Text(String(format: "速度漂移 %+.1f BPM", model.beatDrift))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .font(.caption.monospacedDigit())
            }
            HStack(spacing: 12) {
                BeatDots(barPhase: model.barPhase, phase: model.beatPhase, active: model.beatLocked)
                Text(String(format: "4/4 小节内第 %d 拍 · 拍内相位 %.0f%%", model.barPhase + 1, model.beatPhase * 100))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Text(String(format: "Half-time %.1f BPM", model.halfCandidate > 0 ? model.halfCandidate : 0))
                Text("·")
                Text(String(format: "Double-time %.1f BPM", model.doubleCandidate > 0 ? model.doubleCandidate : 0))
                Text("·")
                Text("已计拍 \(model.beatCount)")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            Divider()

            Toggle("手动 BPM 锁定（修正误判或固定网格）", isOn: Binding(
                get: { model.config.beat.manualBPM > 0 },
                set: { on in
                    if on {
                        model.config.beat.manualBPM = model.bpm > 0 ? (model.bpm * 10).rounded() / 10 : 126
                    } else {
                        model.config.beat.manualBPM = 0
                    }
                }
            ))
            if model.config.beat.manualBPM > 0 {
                HStack(spacing: 10) {
                    Slider(value: model.cfg(\.beat.manualBPM), in: 70...180, step: 0.5)
                    Text(String(format: "%.1f", model.config.beat.manualBPM))
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                    Button("−1") { model.config.beat.manualBPM = max(70, model.config.beat.manualBPM - 1) }
                        .controlSize(.small)
                    Button("+1") { model.config.beat.manualBPM = min(180, model.config.beat.manualBPM + 1) }
                        .controlSize(.small)
                }
                HStack(spacing: 8) {
                    Button("采用当前识别值") {
                        if model.bpm > 0 { model.config.beat.manualBPM = (model.bpm * 10).rounded() / 10 }
                    }
                    .controlSize(.small)
                    Button("×0.5") { model.config.beat.manualBPM = max(70, model.config.beat.manualBPM / 2) }
                        .controlSize(.small)
                    Button("×2") { model.config.beat.manualBPM = min(180, model.config.beat.manualBPM * 2) }
                        .controlSize(.small)
                    Text("手动锁定后忽略自动速度估计，相位仍在拍点上重新对齐。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 段落状态

    private var sectionStateCard: some View {
        Card("段落识别状态", systemImage: "square.stack.3d.up") {
            HStack(spacing: 8) {
                Text(model.section.section.displayName).font(.title3.bold())
                Spacer()
                Tag(text: model.standbyActive ? "\(model.genreProfileName) · 待机" : "\(model.genreProfileName) · \(model.genreStateDetail)", color: Club.hotRed)
            }
            KeyValueRow(key: "段落持续", value: String(format: "%.1f 秒", model.section.timeInSection))
            KeyValueRow(key: "整体强度", value: String(format: "%.0f%%", model.section.intensity * 100))
            KeyValueRow(key: "Build Up 进度", value: String(format: "%.0f%%", model.section.buildProgress * 100))
            KeyValueRow(key: "Drop 脉冲", value: String(format: "%.2f", model.section.dropPulse))
            BarMeter(value: model.section.intensity, color: Club.hotRed)
            Text("段落由响度趋势、低频密度、高频能量与节拍连续性联合判定，带滞回避免抖动。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 频谱

    private var spectrumCard: some View {
        Card("实时频谱（64 个对数频段）", systemImage: "waveform.path.ecg") {
            Canvas { ctx, size in
                let bins = model.features.spectrum
                guard !bins.isEmpty else { return }
                let n = bins.count
                let gap: CGFloat = 2
                let w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
                for (i, v) in bins.enumerated() {
                    let h = max(1, CGFloat(min(max(v, 0), 1)) * size.height)
                    let rect = CGRect(x: CGFloat(i) * (w + gap), y: size.height - h, width: w, height: h)
                    let hue = (0.97 + 0.09 * Double(i) / Double(max(n - 1, 1))).truncatingRemainder(dividingBy: 1.0)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(Color(hue: hue, saturation: 0.9, brightness: 0.95)))
                }
            }
            .frame(height: 130)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Club.inset))
            HStack(spacing: 18) {
                Text(String(format: "RMS %.1f dBFS", model.features.rmsDB))
                Text(String(format: "频谱通量 %.2f", model.features.flux))
                Text(String(format: "低频通量 %.2f", model.features.lowFlux))
                Text(String(format: "瞬态 %.2f", model.features.transient))
                Text(String(format: "频谱重心 %.2f", model.features.centroid))
                Text(String(format: "DSP %.2f ms/缓冲", model.dspMs))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - 频段配置

    private var bandConfigCard: some View {
        Card("频段划分（Hz，可调）", systemImage: "slider.horizontal.3") {
            bandRow("Sub Bass", low: model.cfg(\.bands.sub.low), high: model.cfg(\.bands.sub.high), value: model.features.sub)
            bandRow("Bass", low: model.cfg(\.bands.bass.low), high: model.cfg(\.bands.bass.high), value: model.features.bass)
            bandRow("Mid", low: model.cfg(\.bands.mid.low), high: model.cfg(\.bands.mid.high), value: model.features.mid)
            bandRow("High", low: model.cfg(\.bands.high.low), high: model.cfg(\.bands.high.high), value: model.features.high)
            HStack {
                Text("不同混音的曲目低频重心不同；若 Kick 偏弱可把 Bass 上限调高，或把 Sub 下限降到 30 Hz 以下。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("恢复默认频段") {
                    model.config.bands = BandConfig()
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func bandRow(_ name: String, low: Binding<Float>, high: Binding<Float>, value: Float) -> some View {
        HStack(spacing: 8) {
            Text(name).font(.caption.weight(.medium)).frame(width: 70, alignment: .leading)
            TextField("", value: low, format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder).frame(width: 62)
            Text("–").foregroundStyle(.secondary)
            TextField("", value: high, format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder).frame(width: 68)
            Text("Hz").font(.caption).foregroundStyle(.secondary).frame(width: 22, alignment: .leading)
            BarMeter(value: value, color: Club.magenta)
            Text(String(format: "%.2f", value)).font(.caption.monospacedDigit()).frame(width: 38, alignment: .trailing)
        }
    }

    // MARK: - 节拍参数

    private var beatConfigCard: some View {
        Card("节拍识别参数", systemImage: "dial.medium") {
            HStack(spacing: 10) {
                Text("风格先验 BPM").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Slider(value: model.cfg(\.beat.preferredBPM), in: 100...150, step: 1)
                Text("\(Int(model.config.beat.preferredBPM))").monospacedDigit().frame(width: 34, alignment: .trailing)
            }
            Text("先验只做轻度加权（权重 \(String(format: "%.2f", model.config.beat.preferredWeight))），House / Tech House / Melodic House 建议 122–130。")
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Text("BPM 范围").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                TextField("", value: model.cfg(\.beat.minBPM), format: .number.precision(.fractionLength(0)))
                    .textFieldStyle(.roundedBorder).frame(width: 60)
                Text("–").foregroundStyle(.secondary)
                TextField("", value: model.cfg(\.beat.maxBPM), format: .number.precision(.fractionLength(0)))
                    .textFieldStyle(.roundedBorder).frame(width: 60)
                Spacer()
                Text("连续稳定阈值 \(String(format: "%.2f", model.config.beat.stableConfidence))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Text("力度冲击阈值").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Slider(value: model.cfg(\.beat.onsetThreshold), in: 0.04...0.35)
                Text(String(format: "%.2f", model.config.beat.onsetThreshold)).monospacedDigit().frame(width: 34, alignment: .trailing)
            }
            HStack(spacing: 10) {
                Text("静音阈值").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Slider(value: model.cfg(\.silenceThresholdDB), in: -70 ... -20, step: 1)
                Text("\(Int(model.config.silenceThresholdDB)) dB").monospacedDigit().frame(width: 54, alignment: .trailing)
            }
            Text("测试常用 BPM：120 / 122 / 124 / 126 / 128 / 130 / 132 / 135。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}