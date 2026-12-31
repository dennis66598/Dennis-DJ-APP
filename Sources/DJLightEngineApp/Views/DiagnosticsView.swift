import SwiftUI
import AppKit
import DJLightEngineCore

struct DiagnosticsView: View {
    let model: AppModel
    /// 由 RootView 传入的刷新令牌：让视图值随模型变化而不同，触发 SwiftUI 重新求值
    let revision: Int

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        return df
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("兼容性测试与环境诊断").font(.title2.bold())
                    Text("逐项验证不同音频输出路径下 ScreenCaptureKit 能否采集到 Rekordbox 的音频；结果如实记录，不掩盖失败项。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                scenarioCard
                loopbackGuideCard
                reportCard
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .onAppear {
            if model.diagnostics == nil { model.runDiagnostics() }
        }
    }

    // MARK: - 场景测试

    private var scenarioCard: some View {
        Card("音频输出场景测试（A–G）", systemImage: "checklist") {
            HStack(spacing: 10) {
                Circle().fill(captureStateColor(model.captureState)).frame(width: 9, height: 9)
                Text("当前采集状态：\(model.captureState.title)")
                Spacer()
                Text("每项测试 6 秒：判定通过 = 收到音频缓冲且峰值 > −40 dBFS")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.callout)

            if !model.captureState.isActive {
                Text("开始前请先让采集状态进入「已连接 · 暂无声音」或「正在接收音乐」。如果使用 ScreenCaptureKit 且无其他输出路径可用，请先看下方 BlackHole 备用方案。")
                    .font(.caption)
                    .foregroundStyle(Club.ember)
            }

            ForEach(ScenarioCatalog.all) { def in
                scenarioRow(def)
                if def.id != ScenarioCatalog.all.last?.id { Divider() }
            }
        }
    }

    private func scenarioRow(_ def: ScenarioDefinition) -> some View {
        let active = model.scenarioTestActive == def.id
        return HStack(alignment: .top, spacing: 12) {
            Text(def.id)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Club.hotRed.opacity(0.15)))
            VStack(alignment: .leading, spacing: 4) {
                Text(def.title).font(.callout.weight(.semibold))
                Text(def.detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let r = model.scenarioResults[def.id] {
                    HStack(spacing: 8) {
                        Tag(text: r.passed ? "通过" : "未通过", color: r.passed ? .green : .red)
                        Text(r.detail).font(.caption).foregroundStyle(r.passed ? Color.secondary : Color.orange)
                        Text(Self.dateFormatter.string(from: r.date)).font(.caption2).foregroundStyle(.tertiary)
                    }
                } else {
                    Text("未测试").font(.caption).foregroundStyle(.tertiary)
                }
                if active {
                    HStack(spacing: 8) {
                        ProgressView(value: 6.0 - model.scenarioTestRemaining, total: 6.0)
                            .frame(width: 180)
                        Text(String(format: "测试中… %.1f 秒（请让 Rekordbox 播放音乐）", model.scenarioTestRemaining))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Club.ember)
                    }
                }
            }
            Spacer()
            Button(active ? "测试中" : "开始 6 秒测试") {
                model.startScenarioTest(def.id)
            }
            .disabled(active || model.scenarioTestActive != nil || !model.captureState.isActive)
            .controlSize(.regular)
        }
        .padding(.vertical, 2)
    }

    // MARK: - BlackHole 指引

    private var loopbackGuideCard: some View {
        Card("备用方案：BlackHole 虚拟音频回环", systemImage: "arrow.triangle.loop.arrow") {
            let candidates = model.loopbackCandidates
            HStack(spacing: 8) {
                Image(systemName: candidates.isEmpty ? "exclamationmark.triangle" : "checkmark.circle")
                    .foregroundStyle(candidates.isEmpty ? .orange : .green)
                Text(candidates.isEmpty
                     ? "当前系统未检测到 BlackHole 等回环虚拟设备，备用方案暂不可用。"
                     : "检测到回环/虚拟设备：\(candidates.map { $0.name }.joined(separator: "、"))")
                    .font(.callout)
            }
            VStack(alignment: .leading, spacing: 6) {
                guideStep(1, "自行下载并安装 BlackHole（如 2ch 版本）。本软件不会自动安装虚拟声卡驱动，也不会改动系统音频设备。")
                guideStep(2, "打开「音频 MIDI 设置」→ 左下角 + → 创建「多输出设备」，同时勾选你平时听音的扬声器/耳机/声卡与 BlackHole 2ch，并把该多输出设备设为系统输出。")
                guideStep(3, "Rekordbox → 偏好设置 → 音频 → 输出设备选择刚创建的多输出设备，确认能正常听到声音。")
                guideStep(4, "回到 DJ Light Engine → 设置 → 采集模式选择「虚拟声卡回环输入」，设备选择 BlackHole 2ch。")
            }
            HStack(spacing: 10) {
                Button("打开音频 MIDI 设置") { openAudioMIDISetup() }
                Button("前往采集设置") { model.selectedPage = .settings }
                Button("刷新设备列表") { model.reloadAudioDevices() }
                Spacer()
                Text("备用方案只有在你实际完成测试并看到音频峰值后才算可用。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func guideStep(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n).").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 18, alignment: .leading)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func openAudioMIDISetup() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Audio MIDI Setup.app")
        NSWorkspace.shared.open(url)
    }

    // MARK: - 诊断报告

    private var reportCard: some View {
        Card("环境诊断报告", systemImage: "doc.text.magnifyingglass") {
            HStack(spacing: 10) {
                Button {
                    model.runDiagnostics()
                } label: {
                    Label("重新检测", systemImage: "arrow.clockwise")
                }
                Button {
                    model.exportDiagnostics()
                } label: {
                    Label("导出 Markdown 并显示", systemImage: "square.and.arrow.up")
                }
                .disabled(model.diagnostics == nil)
                if let report = model.diagnostics {
                    Text("生成于 \(report.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let report = model.diagnostics {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.lines.indices, id: \.self) { i in
                        let item = report.lines[i]
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(item.0).foregroundStyle(.secondary).frame(width: 170, alignment: .leading)
                            Text(item.1).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.callout)
                    }
                }
            } else {
                Text("点击「重新检测」生成当前环境快照。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}