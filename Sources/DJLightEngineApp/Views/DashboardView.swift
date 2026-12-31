import SwiftUI
import DJLightEngineCore

struct DashboardView: View {
    let model: AppModel
    let revision: Int

    private var red: RedEngineSettings { model.config.red }
    private var genre: GenreEngineSettings { model.config.genre }
    private var activeGenreAccent: Color {
        genreAccentColor(model.genreProfileID, custom: genre.activeCustomProfile)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    statusRow
                    waveformCard
                    ledPreviewCard
                    HStack(alignment: .top, spacing: 12) {
                        powerCard
                        logCard
                    }
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity)

            Rectangle().fill(Club.stroke).frame(width: 1)

            ScrollView {
                controlPanel
                    .padding(14)
            }
            .frame(width: 312)
        }
    }

    // MARK: - 状态行（BPM / Beat / 能量 / 当前场景）

    private var statusRow: some View {
        HStack(alignment: .top, spacing: 10) {
            bpmCard
            beatCard
            energyCard
            sceneCard
        }
    }

    private var bpmCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("BPM")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Club.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(model.bpm > 0 ? String(format: "%.1f", model.bpm) : "--")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Club.hotRed)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("BPM")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Club.textSecondary)
            }
            Text(model.beatLocked ? String(format: "锁拍 · 置信度 %.0f%%", model.beatConfidence * 100) : "等待锁拍")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Club.textSecondary)
                .lineLimit(1)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Club.stroke, lineWidth: 1))
    }

    private var beatCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BEAT")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Club.textTertiary)
            BeatDots(barPhase: model.barPhase, phase: model.beatPhase, active: model.beatLocked)
            Text(String(format: "4/4 第 %d 拍 · 相位 %.0f%%", model.barPhase + 1, model.beatPhase * 100))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Club.textSecondary)
                .lineLimit(1)
            Text("已计拍 \(model.beatCount)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Club.textTertiary)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Club.stroke, lineWidth: 1))
    }

    private var energyCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("音乐能量")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Club.textTertiary)
            Text(String(format: "%.0f%%", energyPercent))
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Club.ember)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            BarMeter(value: Float(energyPercent) / 100, color: Club.ember, height: 6)
            Text(String(format: "RMS %.1f dBFS · 段落 %@", model.features.rmsDB, model.section.section.displayName))
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(Club.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Club.stroke, lineWidth: 1))
    }

    private var energyPercent: Double {
        let v = (Double(model.features.rmsDB) + 45) / 33.0
        return min(max(v, 0), 1) * 100
    }

    private var sceneCard: some View {
        let color = activeGenreAccent
        let profile: GenreProfile = model.genreProfileID == .custom
            ? GenreProfiles.custom(genre.activeCustomProfile ?? model.customDraft)
            : GenreProfiles.builtIn(model.genreProfileID)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("\(profile.id.code) · GENRE")
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Tag(
                    text: model.blackout ? "BLACKOUT" : model.genreState.displayName,
                    color: model.blackout ? Club.ember : color
                )
            }
            Text(model.genreProfileName)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(Club.warmWhite)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("\(model.genreStateDetail) · \(profile.summary)")
                .font(.system(size: 10))
                .foregroundStyle(Club.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(LinearGradient(colors: [Club.card, Club.cardAlt.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(color.opacity(0.55), lineWidth: 1))
    }

    // MARK: - 实时音乐分析波形

    private var waveformCard: some View {
        Card("实时音乐分析波形", systemImage: "waveform") {
            WaveformView(spectrum: model.features.spectrum, height: 116)
            HStack(alignment: .top, spacing: 12) {
                EnergySparkline(history: model.energyHistory)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 3) {
                    miniStat("RMS", String(format: "%.1f dB", model.features.rmsDB))
                    miniStat("通量", String(format: "%.2f", model.features.flux))
                    miniStat("低频通量", String(format: "%.2f", model.features.lowFlux))
                    miniStat("瞬态", String(format: "%.2f", model.features.transient))
                    miniStat("DSP", String(format: "%.2f ms", model.dspMs))
                }
                .frame(width: 120, alignment: .leading)
            }
        }
    }

    private func miniStat(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(Club.textTertiary)
            Spacer()
            Text(v).foregroundStyle(Club.textPrimary.opacity(0.85))
        }
        .font(.system(size: 10.5, design: .monospaced))
        .lineLimit(1)
    }

    // MARK: - LED 动态预览

    private var ledPreviewCard: some View {
        Card("LED 动态预览", systemImage: "lightbulb.led.wide") {
            LedStripPreview(frame: model.previewFrame, height: 58)
            HStack(spacing: 12) {
                Text("降采样预览 \(model.previewFrame.count) 段 → 实际输出 \(model.config.ledCount) 颗")
                Spacer()
                Text(String(format: "渲染 %.0f FPS · 发送 %.0f FPS", model.renderFPS, model.ddpSendFPS > 0 ? model.ddpSendFPS : model.renderFPS))
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Club.textTertiary)
            .lineLimit(1)
        }
    }

    // MARK: - 功率 & 日志

    private var powerCard: some View {
        Card("供电与限流", systemImage: "bolt.fill") {
            let budget = max(model.power.budgetAmps, 0.01)
            BarMeter(value: model.power.estimatedAmps / budget, color: model.power.limited ? Club.ember : Club.hotRed)
            HStack {
                Text(String(format: "%.2f A / %.1f A", model.power.estimatedAmps, model.power.budgetAmps))
                Spacer()
                Text(String(format: "%.1f W", model.power.estimatedWatts))
                Spacer()
                Text(model.power.limited ? String(format: "限流 ×%.2f", model.power.scale) : "未限流")
                    .foregroundStyle(model.power.limited ? Club.ember : Club.textSecondary)
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Club.textPrimary.opacity(0.85))
        }
        .frame(width: 270)
    }

    private var logCard: some View {
        Card("运行日志", systemImage: "text.alignleft") {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(model.logs.suffix(5).reversed())) { entry in
                    LogRow(entry: entry)
                        .lineLimit(1)
                }
                if model.logs.isEmpty {
                    Text("暂无日志").font(.caption).foregroundStyle(Club.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 右侧控制列

    private var controlPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            modeCard
            standbyCard
            parameterCard
        }
    }

    private var modeCard: some View {
        Card("TECH HOUSE 经典场景（RED 1.0）", systemImage: "square.grid.2x2") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(RedScene.modes, id: \.self) { scene in
                    modeButton(scene)
                }
            }
            Text(autoHint)
                .font(.system(size: 9.5))
                .foregroundStyle(Club.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var autoHint: String {
        if genre.autoLighting {
            return "AUTO LIGHTING 开启 · 点击任一场景 = 切回 TECH HOUSE 并锁定 MANUAL；其它风格在 GENRE STUDIO 选择"
        }
        if genre.activeGenre == .techHouse {
            return "MANUAL · 锁定 \(red.manualScene.title)，点击其它模式即可切换"
        }
        return "MANUAL · \(model.genreProfileName) 锁定 GROOVE；点击场景切回 TECH HOUSE 并锁定"
    }

    private func modeButton(_ scene: RedScene) -> some View {
        let active = !genre.autoLighting && genre.activeGenre == .techHouse && red.manualScene == scene
        let running = genre.activeGenre == .techHouse && model.redScene == scene
        let color = clubSceneColor(scene)
        return Button {
            model.setManualScene(scene)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Text(scene.code)
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(active ? Club.warmWhite.opacity(0.85) : Club.textTertiary)
                    Spacer(minLength: 1)
                    if running {
                        Circle().fill(Club.hotRed).frame(width: 5, height: 5)
                    }
                }
                Text(scene.title)
                    .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(active ? Club.warmWhite : Club.textPrimary.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(active
                          ? LinearGradient(colors: [Club.mainRed.opacity(0.9), Club.deepRed.opacity(0.95)], startPoint: .topLeading, endPoint: .bottomTrailing)
                          : LinearGradient(colors: [Club.cardAlt.opacity(0.75), Club.cardAlt.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(active ? Club.hotRed.opacity(0.85) : (running ? color.opacity(0.6) : Club.stroke), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var standbyCard: some View {
        Card("待机风格 · TECH HOUSE", systemImage: "moon.stars") {
            let styles: [StandbyStyle] = [.bloodFlow, .darkAmbient, .redBreathing]
            HStack(spacing: 6) {
                ForEach(styles, id: \.self) { style in
                    let active = red.standby == style
                    Button {
                        model.selectStandby(style)
                    } label: {
                        VStack(spacing: 2) {
                            Text(style.scene.title)
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(active ? "已选" : "切换")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(active ? Club.hotRed : Club.textTertiary)
                        }
                        .foregroundStyle(active ? Club.warmWhite : Club.textSecondary)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(active ? Club.crimson.opacity(0.55) : Club.cardAlt.opacity(0.6))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(active ? Club.hotRed.opacity(0.7) : Club.stroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("静音 \(String(format: "%.1f", red.standbySettleSeconds)) 秒后进入待机，检测到音乐立即退出")
                .font(.system(size: 9.5))
                .foregroundStyle(Club.textTertiary)
        }
    }

    private var parameterCard: some View {
        Card("实时参数", systemImage: "slider.horizontal.3") {
            VStack(spacing: 8) {
                ControlSlider(
                    title: "MASTER BRIGHTNESS · 总亮度",
                    valueText: "\(Int(red.masterBrightness * 100))%",
                    binding: model.cfg(\.red.masterBrightness),
                    range: 0...RedEngineSettings.maxMasterBrightness,
                    accent: Club.hotRed
                )
                ControlSlider(
                    title: "ENERGY · 整体能量",
                    valueText: String(format: "%.2f×", red.energy),
                    binding: model.cfg(\.red.energy),
                    range: 0.25...1.8,
                    accent: Club.ember
                )
                ControlSlider(
                    title: "SPEED · 动态速度",
                    valueText: String(format: "%.2f×", red.speed),
                    binding: model.cfg(\.red.speed),
                    range: 0.2...2.5
                )
                ControlSlider(
                    title: "SENSITIVITY · 节奏灵敏度",
                    valueText: String(format: "%.2f×", red.sensitivity),
                    binding: model.cfg(\.red.sensitivity),
                    range: 0.4...2.0
                )
                ControlSlider(
                    title: "SATURATION · 颜色强度",
                    valueText: String(format: "%.2f", red.saturation),
                    binding: model.cfg(\.red.saturation),
                    range: 0...1.5,
                    accent: Club.magenta
                )
                ControlSlider(
                    title: "TAIL LENGTH · 光迹长度",
                    valueText: "\(Int(red.tailLength * 100))%",
                    binding: model.cfg(\.red.tailLength),
                    range: 0.05...1.0,
                    accent: Club.scarlet
                )
                ControlSlider(
                    title: "PULSE STRENGTH · 脉冲强度",
                    valueText: String(format: "%.2f×", red.pulseStrength),
                    binding: model.cfg(\.red.pulseStrength),
                    range: 0...1.6,
                    accent: Club.scarlet
                )
                ControlSlider(
                    title: "TRANSITION · 场景平滑度",
                    valueText: "\(Int(red.transitionSmoothness * 100))%",
                    binding: model.cfg(\.red.transitionSmoothness),
                    range: 0...1
                )
                Rectangle().fill(Club.stroke).frame(height: 1)
                Toggle(isOn: model.cfg(\.red.strobeProtection)) {
                    HStack(spacing: 4) {
                        Text("STROBE GUARD · 频闪保护")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Club.textSecondary)
                        Spacer()
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(Club.hotRed)
            }
        }
    }
}
