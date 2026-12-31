import SwiftUI
import AppKit
import DJLightEngineCore

struct SettingsView: View {
    let model: AppModel
    /// 由 RootView 传入的刷新令牌：让视图值随模型变化而不同，触发 SwiftUI 重新求值
    let revision: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设置").font(.title2.bold())
                    Text("所有改动自动保存到 ~/Library/Application Support/DJLightEngine/config.json，立即生效。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                wizardCard
                captureCard
                engineCard
                devicesCard
                filesCard
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .onAppear { model.reloadAudioDevices() }
    }

    // MARK: - 首次配置向导

    private var wizardCard: some View {
        Card("首次配置向导", systemImage: "wand.and.stars") {
            HStack(spacing: 12) {
                Text(model.config.firstRunCompleted ? "已完成首次配置：\(model.config.ledChipset.shortName) · \(model.config.ledCount) 像素 · 亮度上限 \(Int((model.config.red.masterBrightness * 100).rounded()))%" : "尚未完成首次配置向导")
                    .font(.callout)
                    .foregroundStyle(Club.textPrimary.opacity(0.9))
                Spacer()
                Button("重新运行首次配置向导") { model.openSetupWizard() }
                    .buttonStyle(.borderedProminent)
            }
            Text("向导会依次检查环境、音频权限、WLED 发现与连接、灯带型号 / 像素数 / RGB 顺序、最大亮度、灯带测试与音频测试，共 12 步。已有配置不会被清除，只会按你的选择更新。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 采集

    private var captureCard: some View {
        Card("音频采集", systemImage: "waveform.badge.mic") {
            Picker("采集模式", selection: model.cfg(\.captureMode)) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.radioGroup)

            if model.config.captureMode == .screenCaptureKit {
                Text("ScreenCaptureKit 只采集 Rekordbox 这一个应用正在输出的音频，不受当前输出设备影响（内置扬声器、USB 声卡、DJ 控制器 Master / Cue 均可）。需要「屏幕与系统音频录制」权限。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Circle()
                        .fill(model.permissionGranted ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)
                    Text(model.permissionGranted ? "屏幕与系统音频录制权限：已授权" : "屏幕与系统音频录制权限：未授权")
                        .font(.callout)
                    Spacer()
                    Button("打开系统设置") { model.openScreenRecordingSettings() }
                        .controlSize(.small)
                    Button("重启应用") { model.relaunchApp() }
                        .controlSize(.small)
                }
                Text("提示：在系统设置中首次勾选后，macOS 通常需要重启本应用权限才生效，请点「重启应用」。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                loopbackSection
            }

            Divider()

            Toggle("自动监控 Rekordbox 并驱动灯光（关闭后仅本地渲染，不采集）", isOn: model.cfg(\.autoMonitor))
            HStack(spacing: 10) {
                Toggle("登录时自动启动 DJ Light Engine", isOn: model.cfg(\.launchAtLogin))
                Spacer()
                Text(LaunchAtLogin.isEnabled ? "系统登录项：已注册" : "系统登录项：未注册")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Text("Rekordbox Bundle Identifier").foregroundStyle(.secondary)
                TextField("com.pioneerdj.rekordboxdj", text: model.cfg(\.rekordboxBundleID))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                Text("只按 Bundle ID 识别，不按应用名称。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var loopbackSection: some View {
        let inputs = model.audioDevices.filter { $0.inputChannels > 0 }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("回环输入设备").foregroundStyle(.secondary)
                Picker("", selection: model.cfg(\.loopbackDeviceUID)) {
                    Text("未选择").tag("")
                    ForEach(inputs) { d in
                        Text("\(d.name)\(d.isVirtual ? "（虚拟）" : "")").tag(d.uid)
                    }
                }
                .labelsHidden()
                .frame(width: 300)
                Button("刷新设备") { model.reloadAudioDevices() }
                    .controlSize(.small)
            }
            if !AudioDeviceCatalog.hasBlackHole() {
                Text("未检测到 BlackHole。备用方案需要你先自行安装 BlackHole，并在「音频 MIDI 设置」里创建多输出设备（同时勾选扬声器与 BlackHole），再到 Rekordbox 把输出设备设为该多输出设备。详细步骤见「兼容性测试」页。")
                    .font(.caption)
                    .foregroundStyle(Club.ember)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("该模式用 AVAudioEngine 从所选输入设备读取音频；只有真实完成场景测试并通过，才算备用方案可用。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 引擎

    private var engineCard: some View {
        Card("渲染与分析", systemImage: "gearshape.2") {
            HStack(spacing: 12) {
                Text("渲染帧率").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Picker("", selection: model.cfg(\.fps)) {
                    Text("30 FPS（推荐）").tag(30)
                    Text("45 FPS").tag(45)
                    Text("60 FPS").tag(60)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 260)
                Text("RED 引擎目标 30 FPS；DDP 每帧 1 个 UDP 包（≤300 像素），发送耗时过高或出错时自动抽帧降速、恢复后逐级回满。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Text("本底噪声").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Slider(value: model.cfg(\.noiseFloorDB), in: -90 ... -30, step: 1)
                Text("\(Int(model.config.noiseFloorDB)) dB").monospacedDigit().frame(width: 54, alignment: .trailing)
            }
            HStack(spacing: 12) {
                Text("静音阈值").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Slider(value: model.cfg(\.silenceThresholdDB), in: -70 ... -20, step: 1)
                Text("\(Int(model.config.silenceThresholdDB)) dB").monospacedDigit().frame(width: 54, alignment: .trailing)
            }
            Text("低于静音阈值并持续「待机判定时间」（默认 3.5 秒，可在灯光场景页调整）后进入所选待机风格（默认 BLOOD FLOW）；检测到音乐立即退出待机，短暂停顿不会误触发。阈值以下的能量在特征归一化中视为 0。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 本机设备

    private var devicesCard: some View {
        Card("本机音频设备（CoreAudio 只读枚举）", systemImage: "hifispeaker.2") {
            HStack(spacing: 10) {
                Text("默认输出：\(model.defaultOutputName)").font(.callout)
                Spacer()
                Button("刷新") { model.reloadAudioDevices() }.controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.audioDevices) { d in
                    HStack(spacing: 8) {
                        Text(d.name).font(.callout).frame(width: 240, alignment: .leading).lineLimit(1)
                        Text(d.transport).font(.caption).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                        Text("输出 \(d.outputChannels) / 输入 \(d.inputChannels)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 130, alignment: .leading)
                        Text(String(format: "%.0f Hz", d.sampleRate)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
                        if d.isVirtual { Tag(text: "虚拟", color: .purple) }
                        if d.uid == model.config.loopbackDeviceUID { Tag(text: "当前回环输入", color: .green) }
                        Spacer()
                    }
                }
            }
        }
    }

    // MARK: - 文件

    private var filesCard: some View {
        Card("配置与文件", systemImage: "folder") {
            KeyValueRow(key: "配置文件", value: AppPaths.configURL.path)
            KeyValueRow(key: "运行日志", value: AppPaths.logURL.path)
            KeyValueRow(key: "场景测试结果", value: ScenarioStore.fileURL.path)
            HStack(spacing: 10) {
                Button("立即保存配置") { model.saveConfigNow() }
                Button("恢复默认配置") { model.resetConfigToDefaults() }
                Button("在 Finder 中显示配置目录") {
                    NSWorkspace.shared.activateFileViewerSelecting([AppPaths.configURL])
                }
                Spacer()
            }
        }
    }
}