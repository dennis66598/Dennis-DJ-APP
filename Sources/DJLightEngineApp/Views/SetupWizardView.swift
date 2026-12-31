import SwiftUI
import AppKit
import DJLightEngineCore

/// 首次配置向导（First Run Setup Wizard）：12 步引导新用户完成环境检查、音频授权、WLED 发现与连接、
/// 灯带参数、亮度上限、灯带测试与音频测试。只在首次启动自动出现，完成后写入本机 config.json。
struct SetupWizardView: View {
    let model: AppModel
    let revision: Int

    private var state: SetupWizardState { model.setupWizard }
    private var step: SetupWizardStep { model.setupWizard.step }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Club.stroke).frame(height: 1)
            HStack(spacing: 0) {
                stepList
                Rectangle().fill(Club.stroke).frame(width: 1)
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            stepHeader
                            stepContent
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Rectangle().fill(Club.stroke).frame(height: 1)
                    navBar
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Club.bg)
            }
            Rectangle().fill(Club.stroke).frame(height: 1)
            footer
        }
        .background(Club.bg)
    }

    // MARK: - 顶栏

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(colors: [Club.mainRed, Club.deepRed], startPoint: .topLeading, endPoint: .bottomTrailing))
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
                Text("FIRST RUN SETUP · 首次配置向导")
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(2.0)
                    .foregroundStyle(Club.hotRed)
            }
            Spacer()
            Text("STEP \(String(format: "%02d", state.step.number)) / \(state.step.total)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Club.warmWhite)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Club.card))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Club.strokeStrong, lineWidth: 1))
            Button("暂缓，稍后设置") { model.closeSetupWizard() }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(Club.textSecondary)
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background(Color(hex: 0x0C080A))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Club.textTertiary)
            Text("所有配置只保存在这台 Mac 的本地配置文件（~/Library/Application Support/DJLightEngine/config.json），不会上传到任何服务器或 GitHub。")
                .font(.system(size: 10))
                .foregroundStyle(Club.textTertiary)
            Spacer()
            Text("v2.0.0")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Club.textTertiary)
        }
        .padding(.horizontal, 18)
        .frame(height: 30)
        .background(Color(hex: 0x0C080A))
    }

    // MARK: - 左侧步骤列表

    private var stepList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                Text("SETUP CHECKLIST")
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(2.0)
                    .foregroundStyle(Club.textTertiary)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
                ForEach(SetupWizardStep.allCases) { s in
                    stepRow(s)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(width: 272)
        .background(Color(hex: 0x0C080A))
    }

    private func stepRow(_ s: SetupWizardStep) -> some View {
        let done = s.rawValue < step.rawValue
        let current = s == step
        let skipped = state.skippedSteps.contains(s.rawValue)
        return Button {
            guard s.rawValue <= step.rawValue else { return }
            model.setupWizard.step = s
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(current ? Club.mainRed : (done ? Club.crimson.opacity(0.55) : Club.card))
                        .frame(width: 22, height: 22)
                    if done {
                        Image(systemName: skipped ? "minus" : "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Club.warmWhite.opacity(0.9))
                    } else {
                        Text("\(s.number)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(current ? Club.warmWhite : Club.textTertiary)
                    }
                }
                Text(s.title)
                    .font(.system(size: 11.5, weight: current ? .semibold : .regular))
                    .foregroundStyle(current ? Club.warmWhite : (done ? Club.textSecondary : Club.textTertiary))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if skipped && s.rawValue < step.rawValue {
                    Text("跳过").font(.system(size: 8.5)).foregroundStyle(Club.ember)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(current ? Club.cardAlt : Color.clear)
                    .padding(.horizontal, 8)
            )
        }
        .buttonStyle(.plain)
        .disabled(s.rawValue > step.rawValue)
    }

    // MARK: - 当前步骤标题

    private var stepHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Club.mainRed.opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Club.strokeStrong, lineWidth: 1))
                Image(systemName: step.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Club.hotRed)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text("STEP \(String(format: "%02d", step.number)) · \(step.title)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Club.warmWhite)
                Text(step.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 步骤内容

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .environment: environmentStep
        case .audioPermission: audioPermissionStep
        case .discoverWLED: discoverStep
        case .manualIP: manualIPStep
        case .testConnection: testConnectionStep
        case .stripModel: stripModelStep
        case .pixelCount: pixelCountStep
        case .colorSetup: colorSetupStep
        case .maxBrightness: maxBrightnessStep
        case .stripTest: stripTestStep
        case .audioTest: audioTestStep
        case .finish: finishStep
        }
    }

    /// 配置文件路径的展示形式：标准路径缩写成 `~/Library/...`，测试时用 DJLE_CONFIG_DIR 指向临时目录也按同样规则缩写。
    private static var displayConfigPath: String {
        let path = AppPaths.configURL.path
        let suffix = "/Library/Application Support/DJLightEngine/config.json"
        if path.hasSuffix(suffix) { return "~" + suffix }
        return path
    }

    private func infoRow(_ k: String, _ v: String, ok: Bool? = nil) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(k).font(.system(size: 11)).foregroundStyle(Club.textTertiary).frame(width: 130, alignment: .leading)
            if let ok {
                Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(ok ? Club.hotRed : Club.ember)
            }
            Text(v).font(.system(size: 12)).foregroundStyle(Club.textPrimary.opacity(0.9)).textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    // 01 环境检查
    private var environmentStep: some View {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let osOK = v.majorVersion >= 14
        return Card("macOS 环境", systemImage: "laptopcomputer") {
            infoRow("系统版本", "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)", ok: osOK)
            infoRow("硬件架构", architectureName, ok: true)
            infoRow("应用版本", "DJ Light Engine 2.0.0（GENRE LIGHTING）", ok: true)
            infoRow("配置文件位置", Self.displayConfigPath, ok: true)
            infoRow("音频采集方式", model.config.captureMode.displayName, ok: true)
            if !osOK {
                Text("需要 macOS 14 及以上版本，请先升级系统。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.ember)
            } else {
                Text("环境满足运行条件。下一步会引导你完成 macOS 的「屏幕与系统音频录制」授权。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
            }
        }
    }

    private var architectureName: String {
        #if arch(arm64)
        return "Apple Silicon（arm64）"
        #elseif arch(x86_64)
        return "Intel（x86_64）"
        #else
        return "未知"
        #endif
    }

    // 02 音频授权
    private var audioPermissionStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Card("授予音频采集权限", systemImage: "waveform.badge.mic") {
                Text("1. 点击「打开系统设置」，在「隐私与安全性 → 屏幕与系统音频录制」中勾选 DJ Light Engine。\n2. 回到本应用点「重启应用」让权限生效；重新打开后向导会从第 1 步开始，已填写的配置不会丢失。\n3. 如果只用虚拟声卡回环（BlackHole）备用方案，可先跳过，再到「设置」切采集模式。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Circle().fill(model.permissionGranted ? Club.hotRed : Club.ember).frame(width: 9, height: 9)
                    Text(model.permissionGranted ? "屏幕与系统音频录制权限：已授权" : "屏幕与系统音频录制权限：未授权")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Club.warmWhite)
                    Spacer()
                    Button("打开系统设置") { model.openScreenRecordingSettings() }
                    Button("重启应用") { model.relaunchApp() }
                }
                Divider()
                HStack(spacing: 10) {
                    Text("采集状态").font(.system(size: 11)).foregroundStyle(Club.textTertiary).frame(width: 130, alignment: .leading)
                    StatusDot(color: captureStateColor(model.captureState), size: 7)
                    Text(model.captureState.title).font(.system(size: 12)).foregroundStyle(Club.textPrimary)
                    Text(model.statusDetail).font(.system(size: 11)).foregroundStyle(Club.textSecondary).lineLimit(1)
                    Spacer()
                }
                HStack(spacing: 10) {
                    Text("输入电平").font(.system(size: 11)).foregroundStyle(Club.textTertiary).frame(width: 130, alignment: .leading)
                    BarMeter(value: levelFraction, color: Club.hotRed, height: 8)
                    Text(String(format: "%.1f dBFS", model.features.rmsDB))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Club.textSecondary)
                        .frame(width: 76, alignment: .trailing)
                }
            }
            Card("没有 Rekordbox 或采集不到？", systemImage: "questionmark.circle") {
                Text("ScreenCaptureKit 方案只采集 Rekordbox 应用输出的音频。若你用的是外置 DJ 控制器且声音走独立声卡而不经过 Rekordbox 软件输出，或系统为受保护的音频路由，请参考 docs/REKORDBOX_SETUP.md 中的兼容性说明与 BlackHole 回环备用方案。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var levelFraction: Float {
        let db = Double(model.features.rmsDB)
        return Float(min(max((db + 60.0) / 60.0, 0), 1))
    }

    // 03 自动发现
    private var discoverStep: some View {
        Card("局域网中的 WLED（Bonjour）", systemImage: "antenna.radiowaves.left.and.right") {
            if model.discoveredWLED.isEmpty {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("正在通过 _wled._tcp 搜索… 如果没有出现设备：确认控制器已上电、和这台 Mac 连的是同一个 Wi-Fi / 局域网、路由器没有开启 AP 隔离。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Club.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(model.discoveredWLED) { d in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(d.name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Club.warmWhite)
                            Text("\(d.host):\(d.port)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Club.textSecondary)
                        }
                        Spacer()
                        Button("使用这台设备") {
                            model.setSetupHostDraft(d.host)
                            model.config.wledHost = d.host
                        }
                        .buttonStyle(.borderedProminent)
                        if SetupWizardRules.normalizeHost(state.hostDraft) == d.host {
                            Tag(text: "已选择", color: Club.hotRed)
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Club.inset))
                }
            }
            Divider()
            HStack {
                Text("当前选择的地址：\(state.hostDraft.isEmpty ? "尚未选择" : state.hostDraft)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(state.hostDraft.isEmpty ? Club.textTertiary : Club.textPrimary)
                Spacer()
                Button("没有发现设备？下一步手动输入") { model.setupWizardSkip() }
                    .controlSize(.small)
            }
        }
    }

    // 04 手动 IP
    private var manualIPStep: some View {
        let host = state.hostDraft
        let valid = host.isEmpty || SetupWizardRules.isValidHost(host)
        return Card("手动填写 WLED 地址", systemImage: "keyboard") {
            HStack(spacing: 10) {
                Text("IP / 主机名").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                TextField("例如 192.168.1.50 或 wled.local", text: hostBinding)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 300)
                Text("DDP 端口").font(.system(size: 12)).foregroundStyle(Club.textSecondary)
                TextField("4048", value: model.cfg(\.wledPort), format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
            }
            if !valid {
                Text("地址格式不正确：只填 IP（如 192.168.1.50）或主机名（如 wled.local），不要带 http:// 或路径。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.ember)
            }
            Text("怎么找 IP：在路由器管理页面的 DHCP 客户端列表里找名为 wled 的设备；或者用手机 Wi-Fi 设置查看；WLED 0.14+ 也可以用 http://wled.local。地址会保存在本机配置文件里，不会上传到 GitHub。")
                .font(.system(size: 11))
                .foregroundStyle(Club.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("默认协议：DDP over UDP 4048（WLED 0.13+ 默认启用）。")
                .font(.system(size: 10.5))
                .foregroundStyle(Club.textTertiary)
        }
    }

    private var hostBinding: Binding<String> {
        Binding(get: { model.setupWizard.hostDraft }, set: { model.setSetupHostDraft($0) })
    }

    // 05 测试通信
    private var testConnectionStep: some View {
        Card("测试 WLED 网络通信", systemImage: "checkmark.shield") {
            HStack(spacing: 10) {
                Text("目标地址").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                Text(state.hostDraft.isEmpty ? "未填写（请返回上一步）" : "\(state.hostDraft):\(Int(model.config.wledPort))")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Club.warmWhite)
                Spacer()
                Button {
                    model.setupWizardProbe()
                } label: {
                    Label("测试连接", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(.borderedProminent)
                .disabled(state.hostDraft.isEmpty || model.setupProbeInFlight)
            }
            if model.setupProbeInFlight {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(state.probeMessage.isEmpty ? "正在连接…" : state.probeMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(Club.textSecondary)
                }
            } else if !state.probeMessage.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: state.probeSucceeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(state.probeSucceeded ? Club.hotRed : Club.ember)
                    Text(state.probeMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(state.probeSucceeded ? Club.textPrimary : Club.ember)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let snap = model.wledSnapshot, state.probeSucceeded {
                Divider()
                infoRow("设备名称", snap.name.isEmpty ? "—" : snap.name)
                infoRow("固件版本", snap.firmware.isEmpty ? "—" : snap.firmware)
                infoRow("架构", snap.architecture.isEmpty ? "—" : snap.architecture)
                infoRow("灯珠数量（运行）", "\(snap.ledCount)")
                infoRow("灯带类型", "\(snap.ledTypeName)（ID \(snap.ledTypeID)）\(snap.ws281xCompatible ? " · 兼容 WS281x" : " · 非 WS281x 类型")", ok: snap.ws281xCompatible)
                infoRow("数据引脚 GPIO", snap.gpio >= 0 ? "\(snap.gpio)" : "—")
                infoRow("Wi-Fi 信号", "\(snap.wifiRSSI) dBm")
            } else if !state.probeSucceeded && !state.probeMessage.isEmpty {
                Text("排查：控制器是否已上电、与这台 Mac 是否连接同一个 Wi-Fi、路由器是否开启 AP 隔离、是否关闭了「WLED 设置 → 网络 → 禁用 Wi-Fi 睡眠」以外的防火墙拦截；固件需 WLED 0.13 以上。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("也可以暂时跳过，稍后在「WLED 设备」页再验证。")
                .font(.system(size: 10.5))
                .foregroundStyle(Club.textTertiary)
        }
    }

    // 06 灯带型号
    private var stripModelStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Card("默认参考配置（不强制）", systemImage: "lightbulb.led.wide") {
                let p = SetupHardwarePreset.ws2815Default
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        infoRow("控制器", p.controller)
                        infoRow("连接 / 协议", "\(p.connection) · \(p.protocolName) · UDP \(p.udpPort)")
                        infoRow("默认灯带", "WS2815 · 12V · 60 或 96 LED/m · 3 m")
                        infoRow("像素数", "约 180（以 WLED 配置 / 实际可寻址像素为准）")
                        infoRow("GPIO", p.gpioNote)
                    }
                }
                Text("以上只是推荐起点；其他正确配置的 WLED 设备同样兼容。购买/接线前请确认灯带电压，12V 与 5V 电源不能混用。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
            }
            Card("选择灯带型号", systemImage: "square.grid.2x2") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(LEDChipset.allCases, id: \.self) { chip in
                        chipCard(chip)
                    }
                }
            }
            Card("快速预设（写入推荐值）", systemImage: "slider.horizontal.3") {
                HStack(spacing: 8) {
                    ForEach(SetupHardwarePreset.all) { preset in
                        Button(preset.name) { model.setupWizardApplyPreset(preset) }
                            .controlSize(.small)
                    }
                }
                Text("当前：\(model.config.ledChipset.shortName) · \(String(format: "%.0f", model.config.psuVoltage))V · \(model.config.ledsPerMeter) LED/m · \(model.config.ledCount) 像素 · \(model.config.ledColorMode.displayName) · \(model.config.ledColorOrder.displayName)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Club.textSecondary)
            }
        }
    }

    private func chipCard(_ chip: LEDChipset) -> some View {
        let active = model.config.ledChipset == chip
        return Button {
            model.setupWizardApplyChipset(chip)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(chip.shortName)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Club.warmWhite)
                    Text("\(String(format: "%.0f", chip.nominalVoltage))V")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Club.hotRed)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder(Club.strokeStrong, lineWidth: 1))
                    Spacer()
                    if active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Club.hotRed) }
                }
                Text(chip.displayName)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Club.textSecondary)
                Text(chip.note)
                    .font(.system(size: 10))
                    .foregroundStyle(Club.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(active ? Club.cardAlt : Club.inset))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? Club.strokeStrong : Club.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // 07 像素数量
    private var pixelCountStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Card("像素数量", systemImage: "number") {
                HStack(spacing: 12) {
                    Text("像素数量").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                    TextField("", value: model.cfg(\.ledCount), format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    Stepper("", value: model.cfg(\.ledCount), in: 1...max(model.config.maxSupportedLEDs, 1))
                        .labelsHidden()
                    Slider(value: Binding(
                        get: { Double(model.config.ledCount) },
                        set: { model.config.ledCount = SetupWizardRules.clampPixels(Int($0.rounded()), max: model.config.maxSupportedLEDs) }
                    ), in: 1...Double(max(model.config.maxSupportedLEDs, 1)), step: 1)
                    .frame(maxWidth: 260)
                    Spacer()
                    ForEach([("3 米", 180), ("4 米", 240), ("5 米", 300)], id: \.1) { item in
                        Button(item.0) { model.config.ledCount = SetupWizardRules.clampPixels(item.1, max: model.config.maxSupportedLEDs) }
                            .controlSize(.small)
                    }
                }
                HStack(spacing: 12) {
                    Text("每米灯珠").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                    TextField("", value: model.cfg(\.ledsPerMeter), format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    Text("颗/米 → 灯带长度 \(String(format: "%.2f", model.config.stripMeters)) 米")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Club.textSecondary)
                    Spacer()
                    if let snap = model.wledSnapshot, snap.ledCount > 0 {
                        Button("采用控制器像素数（\(snap.ledCount)）") { model.setupWizardUseControllerPixels() }
                            .controlSize(.small)
                    }
                }
                Text("像素数是可独立寻址的灯珠数量，不是电源电流；一盏 12V WS2815 的 3 米 60 颗/米灯带约 180 像素。WLED 的「LED 数量」必须与这里一致，否则尾部会截断或出现未驱动像素。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // 08 颜色模式与顺序
    private var colorSetupStep: some View {
        Card("RGB / RGBW 与颜色顺序", systemImage: "circle.hexagongrid") {
            HStack(spacing: 12) {
                Text("通道").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                Picker("", selection: model.cfg(\.ledColorMode)) {
                    ForEach(LEDColorMode.allCases, id: \.self) { m in Text(m.displayName).tag(m) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 260)
            }
            HStack(spacing: 12) {
                Text("颜色顺序").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                HStack(spacing: 8) {
                    ForEach(LEDColorOrder.allCases, id: \.self) { o in
                        Button {
                            model.config.ledColorOrder = o
                        } label: {
                            Text(o.displayName)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(model.config.ledColorOrder == o ? Club.warmWhite : Club.textSecondary)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(model.config.ledColorOrder == o ? Club.mainRed : Club.inset))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("当前颜色顺序：\(model.config.ledColorOrder.displayName) —— \(model.config.ledColorOrder.note)。此设置必须与 WLED 固件「LED Preferences → Color Order」保持一致；如果灯带显示红色却亮了绿色，说明顺序不一致，改这里或在 WLED 里改都可以（本软件发送的是标准 RGB 字节序）。")
                .font(.system(size: 11))
                .foregroundStyle(Club.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.config.ledColorMode == .rgbw {
                Text("RGBW 说明：当前版本的 DDP 实时输出为 3 通道 RGB，W 通道不会单独驱动。如果你的灯带是 RGBW，请在 WLED 里选对应的 RGBW 类型并以 WLED 的实际显示为准，或等待后续版本。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.ember)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let snap = model.wledSnapshot {
                Divider()
                Text("控制器上报的灯带类型：\(snap.ledTypeName)（ID \(snap.ledTypeID)）\(snap.rgbw ? " · RGBW" : " · RGB")")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
            }
        }
    }

    // 09 最大亮度
    private var maxBrightnessStep: some View {
        let fullWhite = PowerLimiter.fullWhiteAmps(ledCount: model.config.ledCount, milliampsPerChannel: model.config.milliampsPerChannel)
        let budget = model.config.powerBudgetAmps
        let over = fullWhite > budget
        return Card("最大亮度上限", systemImage: "sun.max") {
            HStack(spacing: 12) {
                Text("上限").font(.system(size: 12)).foregroundStyle(Club.textSecondary).frame(width: 90, alignment: .leading)
                Slider(value: Binding(
                    get: { model.config.red.masterBrightness },
                    set: { model.config.red.masterBrightness = SetupWizardRules.clampBrightness($0) }
                ), in: 0.05...0.92, step: 0.01)
                .tint(Club.hotRed)
                Text("\(Int((model.config.red.masterBrightness * 100).rounded()))%")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(Club.warmWhite)
                    .frame(width: 54, alignment: .trailing)
            }
            infoRow("散热与护眼", "硬上限 92%；Drop 只做短时亮度提升并带冷却，不会持续强闪。", ok: true)
            infoRow("全白理论电流", String(format: "%.2f A / %.0f W", fullWhite, fullWhite * model.config.psuVoltage), ok: !over)
            infoRow("电源预算", String(format: "%.1f A（%.0fV · %.0fW 额定 · 预留 %.0f%%）", budget, model.config.psuVoltage, model.config.psuRatedWatts, model.config.psuReservePercent), ok: !over)
            if over {
                Text("全白电流超过电源预算：引擎会根据 PowerLimiter 自动整帧缩放限流，不会烧电源。建议正确填写「WLED 设备」页里的电源额定值，或降低像素数/亮度。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.ember)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("电源预算足够覆盖全白峰值，引擎仍会受上限与 soft-clip 保护。")
                    .font(.system(size: 11))
                    .foregroundStyle(Club.textSecondary)
            }
        }
    }

    // 10 灯带测试
    private var stripTestStep: some View {
        Card("运行灯带测试", systemImage: "play.circle") {
            infoRow("WLED 地址", model.config.wledHost.isEmpty ? "未配置（可跳过，稍后在设备页配置）" : "\(model.config.wledHost):\(Int(model.config.wledPort))", ok: !model.config.wledHost.isEmpty)
            infoRow("连接状态", model.wledStatusText, ok: model.wledOnline)
            HStack(spacing: 10) {
                Button {
                    model.showTestPattern()
                    model.setupWizard.didRunStripTest = true
                } label: {
                    Label("发送 3 秒彩虹测试图案", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.config.wledHost.isEmpty)
                if state.didRunStripTest {
                    Tag(text: "已发送", color: Club.hotRed)
                }
            }
            Text("测试图案是沿整条灯带流动的彩虹渐变，用于确认 DDP → Wi-Fi → WLED → 灯带链路正常。如果没有亮：检查控制器是否处于 DDP 实时接收状态、灯带数据线方向（DIN 箭头方向）、共地（GND）是否接好、WLED 的 LED 类型与像素数是否与你的灯带一致。")
                .font(.system(size: 11))
                .foregroundStyle(Club.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // 11 音频输入测试
    private var audioTestStep: some View {
        Card("测试音频输入", systemImage: "waveform.path.ecg") {
            infoRow("采集方式", model.config.captureMode.displayName, ok: true)
            HStack(spacing: 10) {
                Text("采集状态").font(.system(size: 11)).foregroundStyle(Club.textTertiary).frame(width: 130, alignment: .leading)
                StatusDot(color: captureStateColor(model.captureState), size: 7)
                Text(model.captureState.title).font(.system(size: 12)).foregroundStyle(Club.warmWhite)
                Text(model.statusDetail).font(.system(size: 11)).foregroundStyle(Club.textSecondary).lineLimit(1)
                Spacer()
            }
            HStack(spacing: 10) {
                Text("实时电平").font(.system(size: 11)).foregroundStyle(Club.textTertiary).frame(width: 130, alignment: .leading)
                BarMeter(value: levelFraction, color: model.captureState == .receivingMusic ? Club.hotRed : Club.textTertiary, height: 10)
                Text(String(format: "%.1f dBFS", model.features.rmsDB))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Club.textSecondary)
                    .frame(width: 80, alignment: .trailing)
            }
            if model.captureState == .receivingMusic {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Club.hotRed)
                    Text("已收到 Rekordbox 音频，BPM 识别与节拍跟踪正在运行。点「下一步」完成初始化。")
                        .font(.system(size: 12))
                        .foregroundStyle(Club.textPrimary)
                }
            } else {
                Text("请确认 Rekordbox 已打开并正在播放音乐；如果状态一直是「正在等待 Rekordbox」，请回到第 2 步检查权限。临时没有音乐也可以先跳过，稍后在「兼容性测试」页逐项验证。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.config.captureMode == .screenCaptureKit && !model.permissionGranted {
                    Button("打开系统设置授权") { model.openScreenRecordingSettings() }
                        .controlSize(.small)
                }
            }
        }
    }

    // 12 完成
    private var finishStep: some View {
        let c = model.config
        let audioOK = model.captureState == .receivingMusic || model.captureState == .connectedSilent
        return VStack(alignment: .leading, spacing: 12) {
            Card("配置摘要（保存在本机）", systemImage: "checkmark.seal") {
                infoRow("WLED 控制器", c.wledHost.isEmpty ? "未配置（稍后可在 WLED 设备页配置）" : "\(c.wledHost):\(Int(c.wledPort)) · \(model.wledOnline ? "在线" : "未验证")", ok: !c.wledHost.isEmpty && model.wledOnline)
                infoRow("灯带型号", "\(c.ledChipset.displayName) · \(String(format: "%.0f", c.psuVoltage))V · \(c.ledsPerMeter) LED/m", ok: true)
                infoRow("像素数量", "\(c.ledCount) 像素（约 \(String(format: "%.2f", c.stripMeters)) 米）", ok: true)
                infoRow("颜色", "\(c.ledColorMode.displayName) · 颜色顺序 \(c.ledColorOrder.displayName)", ok: true)
                infoRow("最大亮度", "\(Int((c.red.masterBrightness * 100).rounded()))%", ok: true)
                infoRow("音频输入", "\(model.captureState.title)（\(model.config.captureMode == .screenCaptureKit ? "ScreenCaptureKit" : "回环输入")）", ok: audioOK)
                infoRow("当前音乐风格", "\(model.genreProfileName) · AUTO LIGHTING", ok: true)
            }
            Card("接下来", systemImage: "arrow.right.circle") {
                Text("1. 点击「完成并开始使用」保存配置；之后不会再次自动弹出向导（可在「设置」页重新打开）。\n2. 在「Genre Studio」里按当前播放的音乐选择风格；Auto Lighting 会自动处理 Groove / Build / Break / Drop。\n3. 硬件接好前可以先不连 WLED，软件仍会在本机渲染预览；联动真实灯带后再按需在「WLED 设备」页微调。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Club.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !audioOK && c.wledHost.isEmpty {
                    Text("提示：WLED 与音频输入都还没完成验证，仍可点「完成并开始使用」——先完成软件初始化，之后在对应页面继续配置。")
                        .font(.system(size: 11))
                        .foregroundStyle(Club.ember)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 底部导航

    private var navBar: some View {
        let canNext = state.canAdvance(config: model.config)
        let isFinal = step == .finish
        return HStack(spacing: 10) {
            Button {
                model.setupWizardBack()
            } label: {
                Label("上一步", systemImage: "chevron.left")
            }
            .disabled(step == .environment)
            Spacer()
            if !isFinal {
                if step.isSkippable {
                    Button("跳过此步") { model.setupWizardSkip() }
                        .foregroundStyle(Club.textSecondary)
                }
                Button {
                    model.setupWizardNext()
                } label: {
                    Label("下一步", systemImage: "chevron.right")
                }
                .buttonStyle(.borderedProminent)
                .tint(Club.mainRed)
                .disabled(!canNext)
            } else {
                Button {
                    model.completeSetupWizard()
                } label: {
                    Label("完成并开始使用", systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Club.mainRed)
            }
        }
        .padding(.horizontal, 24)
        .frame(height: 58)
        .background(Color(hex: 0x0C080A))
    }
}
