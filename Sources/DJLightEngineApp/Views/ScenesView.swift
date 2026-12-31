import SwiftUI
import DJLightEngineCore

struct ScenesView: View {
    let model: AppModel
    let revision: Int

    private var red: RedEngineSettings { model.config.red }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("RED PSYCHEDELIC · 六种专业灯光场景")
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(RedScene.modes, id: \.self) { scene in
                            sceneCard(scene, standby: false)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("STANDBY · 无音乐待机（默认 BLOOD FLOW）")
                    HStack(alignment: .top, spacing: 12) {
                        ForEach([StandbyStyle.bloodFlow, .darkAmbient, .redBreathing], id: \.self) { style in
                            standbyCard(style)
                        }
                    }
                }

                paletteEditor

                behaviorCard
            }
            .padding(18)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("RED PSYCHEDELIC 灯光场景")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(Club.warmWhite)
            Text("所有场景都是真实的像素算法，同一套颜色从统一调色板引擎读取；可以软件内实时预览，也同步发送到 WS2815 灯带。")
                .font(.callout)
                .foregroundStyle(Club.textSecondary)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 1.5).fill(Club.hotRed).frame(width: 3, height: 11)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(Club.textSecondary)
        }
    }

    // MARK: - 模式卡片

    private func sceneCard(_ scene: RedScene, standby: Bool) -> some View {
        let color = clubSceneColor(scene)
        let running = model.redScene == scene
        let manual = red.mode == .manual && red.manualScene == scene
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(scene.code)
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(color)
                Spacer()
                if running { Tag(text: "当前输出", color: Club.hotRed) }
                if manual { Tag(text: "MANUAL 锁定", color: Club.ember) }
            }
            Text(scene.title)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(Club.warmWhite)
            Text(scene.tagline)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color.opacity(0.95))
            Text(scene.detail)
                .font(.system(size: 11.5))
                .foregroundStyle(Club.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Capsule()
                    .fill(LinearGradient(colors: [Club.deepRed, color, Club.hotRed.opacity(0.6)], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 4)
                Button {
                    model.setManualScene(scene)
                } label: {
                    Text(manual ? "已在播放" : "手动使用")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(manual ? Club.hotRed : Club.warmWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(manual ? Club.deepRed.opacity(0.8) : Club.mainRed.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Club.hotRed.opacity(manual ? 0.8 : 0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Club.card))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(running ? color.opacity(0.75) : Club.stroke, lineWidth: running ? 1.3 : 1)
        )
    }

    private func standbyCard(_ style: StandbyStyle) -> some View {
        let active = red.standby == style
        let color = clubSceneColor(style.scene)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(style.scene.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Club.warmWhite)
                Spacer()
                if active { Tag(text: "当前待机", color: Club.hotRed) }
            }
            Text(style.scene.tagline)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color.opacity(0.95))
            Text(style.scene.detail)
                .font(.system(size: 11))
                .foregroundStyle(Club.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button {
                    model.selectStandby(style)
                } label: {
                    Text(active ? "使用中" : "设为待机")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(active ? Club.hotRed : Club.warmWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(active ? Club.deepRed.opacity(0.8) : Club.cardAlt))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(active ? Club.hotRed.opacity(0.8) : Club.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(active ? color.opacity(0.7) : Club.stroke, lineWidth: 1))
    }

    // MARK: - 统一调色板

    private var paletteEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("COLOR PALETTE ENGINE · 统一红色调色板")
            Card(nil) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("所有场景从同一套调色板按权重取色。权重越高占比越大；全部为 0 时回退默认红色配比。")
                        .font(.system(size: 11))
                        .foregroundStyle(Club.textSecondary)

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(RedPalettePreset.allCases, id: \.self) { preset in
                            paletteRow(preset)
                        }
                    }

                    Rectangle().fill(Club.stroke).frame(height: 1)

                    HStack(spacing: 16) {
                        HStack(spacing: 8) {
                            Text("渐变方向")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Club.textSecondary)
                            Picker("", selection: model.cfg(\.red.palette.direction)) {
                                ForEach(GradientDirection.allCases, id: \.self) { d in
                                    Text(d.displayName).tag(d)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 240)
                        }
                        HStack(spacing: 8) {
                            Text("饱和度")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Club.textSecondary)
                            Slider(value: model.cfg(\.red.palette.saturation), in: 0...1.5)
                                .tint(Club.hotRed)
                                .frame(width: 150)
                            Text(String(format: "%.2f", red.palette.saturation))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Club.warmWhite)
                                .frame(width: 36, alignment: .trailing)
                        }
                        Spacer()
                        Text("总权重 \(Int(red.palette.totalWeight))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Club.textTertiary)
                        Button("重置调色板") {
                            model.config.red.palette = RedPaletteSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func paletteRow(_ preset: RedPalettePreset) -> some View {
        let total = max(red.palette.totalWeight, 1)
        let w = red.palette.weight(for: preset)
        let share = Int((w / total * 100).rounded())
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 5)
                .fill(rgbColor(preset.rgb))
                .frame(width: 26, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
                Text(preset.displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Club.textPrimary)
                    .lineLimit(1)
                Text("\(preset.hexString) · \(share)%")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Club.textTertiary)
            }
            .frame(width: 132, alignment: .leading)
            Slider(value: paletteWeightBinding(preset), in: 0...100)
                .tint(Club.hotRed)
                .controlSize(.small)
            Text("\(Int(w))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Club.warmWhite)
                .frame(width: 26, alignment: .trailing)
        }
    }

    private func paletteWeightBinding(_ preset: RedPalettePreset) -> Binding<Float> {
        switch preset {
        case .deepBloodRed: return model.cfg(\.red.palette.deepBloodRed)
        case .darkCrimson: return model.cfg(\.red.palette.darkCrimson)
        case .scarletRed: return model.cfg(\.red.palette.scarletRed)
        case .hotRed: return model.cfg(\.red.palette.hotRed)
        case .lavaOrange: return model.cfg(\.red.palette.lavaOrange)
        case .darkMagenta: return model.cfg(\.red.palette.darkMagenta)
        case .neonPink: return model.cfg(\.red.palette.neonPink)
        case .warmWhite: return model.cfg(\.red.palette.warmWhite)
        }
    }

    // MARK: - 动效行为

    private var behaviorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("BEHAVIOR · 动效与自动切换")
            Card(nil) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 28) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text("能量波数量（BLOOD FLOW）")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Club.textSecondary)
                                Stepper("\(red.waveCount)", value: model.cfg(\.red.waveCount), in: 1...6)
                                    .font(.system(size: 11, design: .monospaced))
                                    .controlSize(.small)
                            }
                            HStack(spacing: 8) {
                                Text("静音判定时间")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Club.textSecondary)
                                Slider(value: model.cfg(\.red.standbySettleSeconds), in: 1.5...10, step: 0.5)
                                    .tint(Club.hotRed)
                                    .frame(width: 190)
                                Text(String(format: "%.1f 秒", red.standbySettleSeconds))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Club.warmWhite)
                                    .frame(width: 50, alignment: .trailing)
                            }
                            Text("DJ 操作中短暂停音不会立刻掉回待机；持续静音超过该时间后进入所选待机风格，检测到音乐立即退出。")
                                .font(.system(size: 10))
                                .foregroundStyle(Club.textTertiary)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text("追逐方向（FIRE CHASER / INFERNO）")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Club.textSecondary)
                                Picker("", selection: model.cfg(\.red.chaseDirection)) {
                                    ForEach(ChaseDirection.allCases, id: \.self) { d in
                                        Text(d.displayName).tag(d)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .frame(width: 210)
                            }
                            HStack(spacing: 8) {
                                Toggle("频闪保护（限制 RED DROP 白色强调频率）", isOn: model.cfg(\.red.strobeProtection))
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .tint(Club.hotRed)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Club.textSecondary)
                            }
                            Text("总亮度上限 \(Int(RedEngineSettings.maxMasterBrightness * 100))%（硬上限，任何参数都不能突破）；自动模式的事件判断带 0.35 秒去抖、1 秒最小驻留、Drop 6 秒冷却与 5 秒高能驻留，不会因单帧音量尖峰来回跳场景。")
                                .font(.system(size: 10))
                                .foregroundStyle(Club.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}
