import SwiftUI
import DJLightEngineCore

enum AppPage: String, CaseIterable, Identifiable {
    case dashboard
    case genreStudio
    case device
    case scenes
    case analysis
    case diagnostics
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "总览"
        case .genreStudio: return "Genre Studio"
        case .device: return "WLED 设备"
        case .scenes: return "灯光场景"
        case .analysis: return "音频分析"
        case .diagnostics: return "兼容性测试"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .genreStudio: return "rectangle.grid.2x2"
        case .device: return "lightbulb.led.wide"
        case .scenes: return "sparkles"
        case .analysis: return "waveform"
        case .diagnostics: return "stethoscope"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    let model: AppModel
    let revision: Int

    var body: some View {
        if model.showSetupWizard {
            SetupWizardView(model: model, revision: revision)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1160, minHeight: 780)
        } else {
            mainContent
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(Club.stroke).frame(height: 1)
            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(Club.stroke).frame(width: 1)
                Group {
                    switch model.selectedPage {
                    case .dashboard:
                        DashboardView(model: model, revision: revision)
                    case .genreStudio:
                        GenreStudioView(model: model, revision: revision)
                    case .device:
                        DeviceView(model: model, revision: revision)
                    case .scenes:
                        ScenesView(model: model, revision: revision)
                    case .analysis:
                        AnalysisView(model: model, revision: revision)
                    case .diagnostics:
                        DiagnosticsView(model: model, revision: revision)
                    case .settings:
                        SettingsView(model: model, revision: revision)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Club.bg)
            }
            Rectangle().fill(Club.stroke).frame(height: 1)
            bottomBar
        }
        .background(Club.bg)
        .preferredColorScheme(.dark)
        .frame(minWidth: 1160, minHeight: 780)
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 14) {
            // 标识
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [Club.mainRed, Club.deepRed], startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Club.hotRed.opacity(0.5), lineWidth: 1)
                    Image(systemName: "waveform.path")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Club.warmWhite)
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("DJ LIGHT ENGINE")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(Club.warmWhite)
                    Text("GENRE LIGHTING 2.0")
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(2.2)
                        .foregroundStyle(Club.hotRed)
                }
            }

            Text("8 GENRE PROFILES")
                .font(.system(size: 8.5, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(Club.textTertiary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(Club.mainRed.opacity(0.5), lineWidth: 1))

            Spacer(minLength: 12)

            // Rekordbox 音频连接状态
            topStatus(
                title: "REKORDBOX",
                value: model.captureState.title,
                color: captureStateColor(model.captureState)
            )

            // WLED 设备连接状态
            topStatus(
                title: "WLED",
                value: model.wledOnline ? "ONLINE" : (model.config.wledHost.isEmpty ? "未配置" : "OFFLINE"),
                color: model.wledOnline ? Club.hotRed : Club.off
            )

            modeToggle
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(Color(hex: 0x0C080A))
    }

    private func topStatus(title: String, value: String, color: Color) -> some View {
        HStack(spacing: 8) {
            StatusDot(color: color, size: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 8, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Club.textTertiary)
                Text(value)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Club.textPrimary.opacity(0.9))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Club.stroke, lineWidth: 1))
    }

    private var modeToggle: some View {
        HStack(spacing: 2) {
            modeButton("AUTO", active: model.config.genre.autoLighting) {
                model.setAutoMode()
            }
            modeButton("MANUAL", active: !model.config.genre.autoLighting) {
                model.enterManualMode()
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9).fill(Club.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Club.stroke, lineWidth: 1))
    }

    private func modeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(active ? Club.warmWhite : Club.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(active ? Club.mainRed.opacity(0.9) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 侧边栏

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("NAVIGATION")
                .font(.system(size: 8.5, weight: .bold))
                .tracking(2.0)
                .foregroundStyle(Club.textTertiary)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)

            ForEach(AppPage.allCases) { p in
                let active = model.selectedPage == p
                Button {
                    model.selectedPage = p
                } label: {
                    HStack(spacing: 9) {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(active ? Club.hotRed : Color.clear)
                            .frame(width: 2.5, height: 16)
                        Image(systemName: p.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(active ? Club.hotRed : Club.textSecondary)
                            .frame(width: 16)
                        Text(p.title)
                            .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Club.warmWhite : Club.textSecondary)
                        Spacer()
                        if p == .diagnostics, !model.scenarioResults.isEmpty {
                            let passed = model.scenarioResults.values.filter { $0.passed }.count
                            Text("\(passed)/\(ScenarioCatalog.all.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Club.textTertiary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(active ? Club.cardAlt : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 7) {
                Rectangle().fill(Club.stroke).frame(height: 1)
                HStack(spacing: 7) {
                    StatusDot(color: captureStateColor(model.captureState), size: 6)
                    Text(model.captureState.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Club.textPrimary.opacity(0.85))
                        .lineLimit(1)
                }
                HStack(spacing: 7) {
                    StatusDot(color: model.wledOnline ? Club.hotRed : Club.off, size: 6)
                    Text(model.wledOnline ? "WLED 在线" : "WLED 未连接")
                        .font(.system(size: 11))
                        .foregroundStyle(Club.textSecondary)
                }
                Text(model.renderFPS > 0 ? String(format: "%.0f FPS · DSP %.2f ms", model.renderFPS, model.dspMs) : "渲染待机")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Club.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .frame(width: 186)
        .background(Color(hex: 0x0C080A))
    }

    // MARK: - 底部状态栏

    private var bottomBar: some View {
        HStack(spacing: 16) {
            bottomItem("WLED", model.wledStatusText, color: model.wledOnline ? Club.hotRed : Club.off)
            bottomItem("DDP", ddpStatus, color: ddpColor)
            bottomItem("FPS", String(format: "%.0f", model.renderFPS), color: Club.hotRed)
            bottomItem("SEND", model.ddpSendFPS > 0 ? String(format: "%.0f FPS", model.ddpSendFPS) : "—", color: Club.ember)
            bottomItem("灯珠", "\(model.config.ledCount) px · \(String(format: "%.1f m", model.config.stripMeters))", color: Club.textSecondary)
            bottomItem("输出", outputStatus, color: outputColor)

            Spacer(minLength: 8)

            Button {
                model.showTestPattern()
            } label: {
                Label("测试图案", systemImage: "wand.and.stars")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Club.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Club.cardAlt))
            }
            .buttonStyle(.plain)

            Button {
                model.toggleBlackout()
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(model.blackout ? Club.hotRed : Club.off).frame(width: 6, height: 6)
                    Text(model.blackout ? "解除熄灯" : "一键熄灯")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(model.blackout ? Club.hotRed : Club.warmWhite)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(model.blackout ? Club.deepRed.opacity(0.9) : Club.mainRed.opacity(0.85))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Club.hotRed.opacity(model.blackout ? 0.9 : 0.4), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 34)
        .background(Color(hex: 0x0C080A))
    }

    private var ddpStatus: String {
        if model.config.wledHost.isEmpty { return "未配置" }
        if model.blackout { return "已熄灯" }
        return "\(model.config.wledHost):\(Int(model.config.wledPort))"
    }

    private var ddpColor: Color {
        if model.config.wledHost.isEmpty { return Club.off }
        if model.blackout { return Club.ember }
        return Club.hotRed
    }

    private var outputStatus: String {
        if model.blackout { return "BLACKOUT" }
        if model.standbyActive { return "待机 · \(model.genreProfileName)" }
        return "\(model.genreProfileName) · \(model.genreStateDetail)"
    }

    private var outputColor: Color {
        if model.blackout { return Club.ember }
        if model.standbyActive { return Club.textSecondary }
        return genreAccentColor(model.genreProfileID, custom: model.config.genre.activeCustomProfile)
    }

    private func bottomItem(_ key: String, _ value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(1.3)
                .foregroundStyle(Club.textTertiary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
        }
    }
}
