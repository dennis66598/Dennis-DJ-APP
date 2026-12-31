import Foundation
import AppKit
import Combine
import SwiftUI
import QuartzCore
import DJLightEngineCore

enum LogLevel: String {
    case info, success, warning, error
}

struct LogEntry: Identifiable {
    let id = UUID()
    let time: Date
    let level: LogLevel
    let message: String
}

/// 应用总控：状态机、采集服务、分析流水线、渲染循环、WLED 连接、诊断与配置。
/// 约定：所有 @Published 属性的写入都在主线程；渲染在 renderQueue；DSP 在采集回调队列。
final class AppModel: ObservableObject {

    static let shared = AppModel()

    // MARK: - 界面状态

    /// 当前显示的侧边栏页面（界面状态统一由 AppModel 持有，视图层不使用 SwiftUI 宏状态）
    @Published var selectedPage: AppPage = .dashboard

    @Published var config: AppConfig {
        didSet {
            if !suppressConfigHandling && config != oldValue {
                configDidChange(from: oldValue)
            }
        }
    }

    /// 生成指向 config 字段的 SwiftUI Binding（供 TextField / Slider / Toggle 使用）
    func cfg<T>(_ kp: WritableKeyPath<AppConfig, T>) -> Binding<T> {
        Binding(
            get: { [weak self] in self?.config[keyPath: kp] ?? AppConfig()[keyPath: kp] },
            set: { [weak self] newValue in self?.config[keyPath: kp] = newValue }
        )
    }

    @Published var captureState: CaptureState = .waitingForRekordbox
    @Published var statusDetail: String = "等待 Rekordbox 启动…"
    @Published var permissionGranted: Bool = ScreenCaptureService.hasPermission()
    @Published var rekordboxRunning: Bool = false

    @Published var bpm: Double = 0
    @Published var beatConfidence: Float = 0
    @Published var beatPhase: Double = 0
    @Published var barPhase: Int = 0
    @Published var beatStable: Bool = false
    @Published var beatLocked: Bool = false
    @Published var beatDrift: Double = 0
    @Published var beatCount: Int = 0
    @Published var halfCandidate: Double = 0
    @Published var doubleCandidate: Double = 0

    @Published var section: SectionState = SectionState()
    /// RED 引擎当前生效场景（Tech House 内置 Profile 的旧场景视图）
    @Published var redScene: RedScene = .bloodFlow
    /// 当前是否处于待机（无音乐 / 手动选了待机场景）
    @Published var standbyActive: Bool = true
    /// 2.0 · Genre 引擎当前 Profile 与统一四状态
    @Published var genreProfileID: GenreID = .techHouse
    @Published var genreProfileName: String = GenreID.techHouse.displayName
    @Published var genreState: GenreState = .idle
    @Published var genreStateDetail: String = "待机"
    /// Custom Profile 编辑草稿（Genre Studio 编辑区，保存后写入 config.genre.customProfiles）
    @Published var customDraft: CustomGenreProfile = CustomGenreProfile()
    /// 首次配置向导（首次运行自动显示；可在设置页重新打开）
    @Published var showSetupWizard: Bool = false
    @Published var setupWizard: SetupWizardState = SetupWizardState()
    @Published var setupProbeInFlight: Bool = false
    /// 一键熄灯（运行态，不持久化）
    @Published var blackout: Bool = false
    /// DDP 实际发送帧率（自适应抽帧后）
    @Published var ddpSendFPS: Double = 0
    @Published var features: AudioFeatures = AudioFeatures()
    @Published var energyHistory: [Float] = []
    @Published var previewFrame: [RGB] = []
    @Published var power: PowerReport = PowerReport()

    @Published var wledOnline: Bool = false
    @Published var wledStatusText: String = "未配置 WLED 地址"
    @Published var wledSnapshot: WLEDDeviceSnapshot? = nil
    @Published var wledLastError: String? = nil
    @Published var discoveredWLED: [WLEDDiscovery.Device] = []

    @Published var logs: [LogEntry] = []
    @Published var diagnostics: DiagnosticsReport? = nil
    @Published var scenarioResults: [String: ScenarioResult] = [:]
    @Published var scenarioTestActive: String? = nil
    @Published var scenarioTestRemaining: Double = 0

    @Published var audioDevices: [AudioDeviceInfo] = []
    @Published var loopbackCandidates: [AudioDeviceInfo] = []
    @Published var defaultOutputName: String = "—"

    @Published var dspMs: Double = 0
    @Published var packetsSent: UInt64 = 0
    @Published var renderFPS: Double = 0
    @Published var lastWLEDRefresh: Date? = nil

    // MARK: - 内部组件

    private let pipeline: AnalysisPipeline
    private let genreEngine: GenreEngine
    private let transport = DDPTransport()
    private let monitor: RekordboxMonitor
    private let capture = ScreenCaptureService()
    private let loopback = LoopbackCaptureService()
    private let discovery = WLEDDiscovery()

    private let renderQueue = DispatchQueue(label: "com.djlightengine.render", qos: .userInteractive)
    private var renderSettings: AppConfig
    private var renderTimer: DispatchSourceTimer?
    private var scheduledRenderFPS: Int = 60
    private var lastRenderTime: CFTimeInterval = 0
    private var renderTickCounter = 0
    private var fpsWindowStart: CFTimeInterval = 0
    private var fpsWindowFrames = 0
    private var measuredFPS: Double = 0
    private var testPatternUntil: CFTimeInterval = 0

    // RED 场景 / 熄灯 / DDP 自适应抽帧（仅 renderQueue 访问）
    private var renderBlackout = false
    private var sendStride = 1
    private var sendTick = 0
    private var lastSendProblem: CFTimeInterval = 0
    private var lastRecoverAt: CFTimeInterval = 0

    // 采集状态机
    private var generation = 0
    private var reconnectAttempt = 0
    private var reconnectWork: DispatchWorkItem?
    private var permissionTimer: Timer?
    private var watchdogTimer: Timer?
    private var wledPollTimer: Timer?
    private var wledRefreshInFlight = false
    private var connectStartedAt: CFTimeInterval = 0
    /// 音频流启动成功的时刻（看门狗宽限期起点：启动后 4 秒内不判「未收到缓冲」）
    private var connectedAt: CFTimeInterval = 0
    private var awaitingFirstBuffer = false

    // 兼容性测试窗口
    private var scenarioTestEnd: CFTimeInterval = 0
    private var scenarioSawBuffers = false
    private var scenarioPeakDB: Float = -120

    private var suppressConfigHandling = false
    private var configSaveWork: DispatchWorkItem?
    private var started = false
    private var logFileHandle: FileHandle?

    // MARK: - 初始化

    private init() {
        let defaults = AppConfig().sanitized()
        self.config = defaults
        self.renderSettings = defaults
        self.pipeline = AnalysisPipeline(sampleRate: 48000, config: defaults)
        self.genreEngine = GenreEngine(ledCount: defaults.ledCount, settings: defaults.genre, redSettings: defaults.red)
        self.monitor = RekordboxMonitor(bundleID: defaults.rekordboxBundleID)
    }

    // MARK: - 生命周期

    func start() {
        guard !started else { return }
        started = true

        loadConfig()
        if !FileManager.default.fileExists(atPath: AppPaths.configURL.path) {
            saveConfigNow()
        }
        if !config.firstRunCompleted {
            setupWizard = SetupWizardState()
            showSetupWizard = true
        }
        openLogFile()
        reloadAudioDevices()
        scenarioResults = ScenarioStore.load()

        // 采集回调
        capture.onAudio = { [weak self] samples, sr in
            guard let self else { return }
            if self.awaitingFirstBuffer {
                self.awaitingFirstBuffer = false
                let n = samples.count
                let rate = Int(sr)
                DispatchQueue.main.async { self.log("收到首个音频缓冲（\(n) 帧 @ \(rate) Hz），音频链路已打通", .success) }
            }
            self.pipeline.process(samples: samples, sampleRate: sr)
        }
        capture.onStreamStopped = { [weak self] error in
            self?.handleStreamStopped(error)
        }
        loopback.onAudio = { [weak self] samples, sr in
            self?.pipeline.process(samples: samples, sampleRate: sr)
        }

        // Rekordbox 监控
        monitor.bundleID = config.rekordboxBundleID
        monitor.onRunningChanged = { [weak self] running in
            self?.rekordboxRunningChanged(running)
        }
        monitor.start()

        // WLED 发现
        discovery.onChange = { [weak self] devices in
            DispatchQueue.main.async { self?.discoveredWLED = devices }
        }
        discovery.start()

        startRenderTimer()
        startWatchdog()
        startWLEDPolling()
        refreshWLED()

        log("DJ Light Engine 已启动", .success)
        log("Rekordbox Bundle ID：\(config.rekordboxBundleID)；采集模式：\(config.captureMode.displayName)", .info)
    }

    func shutdown() {
        saveConfigNow()
        monitor.stop()
        discovery.stop()
        permissionTimer?.invalidate()
        watchdogTimer?.invalidate()
        wledPollTimer?.invalidate()
        reconnectWork?.cancel()
        renderTimer?.cancel()
        capture.stopFireAndForget()
        loopback.stop()
        renderQueue.sync { transport.closeSocket() }
    }

    // MARK: - 配置

    private func loadConfig() {
        suppressConfigHandling = true
        defer { suppressConfigHandling = false }
        if let data = try? Data(contentsOf: AppPaths.configURL),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            config = decoded.sanitized()
        } else {
            config = AppConfig().sanitized()
        }
        renderSettings = config
        genreEngine.settings = config.genre
        genreEngine.redSettings = config.red
        genreEngine.resize(ledCount: config.ledCount)
        customDraft = config.genre.activeCustomProfile ?? CustomGenreProfile(name: "My Custom")
        pipeline.applyConfig(config)
    }

    private func configDidChange(from old: AppConfig) {
        guard started else { return }
        let new = config.sanitized()
        if new != config {
            config = new
            return
        }
        pipeline.applyConfig(new)

        renderQueue.async { [weak self] in
            guard let self else { return }
            self.genreEngine.settings = new.genre
            self.genreEngine.redSettings = new.red
            self.genreEngine.resize(ledCount: new.ledCount)
            self.transport.configure(host: new.wledHost, port: new.wledPort)
            self.renderSettings = new
        }

        if old.fps != new.fps { restartRenderTimer() }

        if old.wledHost != new.wledHost || old.wledPort != new.wledPort {
            refreshWLED()
        }

        if old.launchAtLogin != new.launchAtLogin {
            applyLaunchAtLogin(new.launchAtLogin)
        }

        if old.captureMode != new.captureMode
            || old.loopbackDeviceUID != new.loopbackDeviceUID
            || old.autoMonitor != new.autoMonitor
            || old.rekordboxBundleID != new.rekordboxBundleID {
            handleCaptureConfigChange()
        }

        scheduleConfigSave()
    }

    private func scheduleConfigSave() {
        configSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveConfigNow() }
        configSaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveConfigNow() {
        try? FileManager.default.createDirectory(at: AppPaths.supportDirectory, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(config) {
            try? data.write(to: AppPaths.configURL, options: .atomic)
        }
    }

    func resetConfigToDefaults() {
        config = AppConfig().sanitized()
        log("配置已恢复默认值", .info)
    }

    private func handleCaptureConfigChange() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        reconnectWork?.cancel()
        if !config.autoMonitor {
            stopAllCapture()
            captureState = .rekordboxNotRunning
            statusDetail = "自动监控已关闭"
            log("自动监控已关闭", .info)
            return
        }
        monitor.updateBundleID(config.rekordboxBundleID)
        if rekordboxRunning {
            reconnectAttempt = 0
            beginConnect()
        } else {
            captureState = .waitingForRekordbox
            statusDetail = "等待 Rekordbox 启动…"
        }
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            log("登录时自动启动：\(enabled ? "已开启" : "已关闭")", .success)
        } catch {
            log("设置登录项失败：\(error.localizedDescription)", .error)
        }
    }

    func reloadAudioDevices() {
        audioDevices = AudioDeviceCatalog.list()
        loopbackCandidates = AudioDeviceCatalog.loopbackCandidates()
        defaultOutputName = AudioDeviceCatalog.defaultOutputDevice()?.name ?? "未知"
    }

    // MARK: - Rekordbox 生命周期

    private func rekordboxRunningChanged(_ running: Bool) {
        rekordboxRunning = running
        if running {
            reconnectAttempt = 0
            log("检测到 Rekordbox 启动（bundle: \(config.rekordboxBundleID)）", .success)
            beginConnect()
        } else {
            generation += 1
            reconnectWork?.cancel()
            permissionTimer?.invalidate()
            permissionTimer = nil
            stopAllCapture()
            pipeline.reset()
            renderQueue.async { [weak self] in self?.genreEngine.reset() }
            captureState = .waitingForRekordbox
            statusDetail = "Rekordbox 已退出，等待下次启动…"
            log("Rekordbox 已退出，音频采集已停止", .info)
        }
    }

    private func stopAllCapture() {
        capture.stopFireAndForget()
        loopback.stop()
    }

    // MARK: - 连接流程

    private func beginConnect() {
        guard rekordboxRunning, config.autoMonitor else { return }
        generation += 1
        let gen = generation
        connectStartedAt = CACurrentMediaTime()
        awaitingFirstBuffer = true

        switch config.captureMode {
        case .screenCaptureKit:
            permissionGranted = ScreenCaptureService.hasPermission()
            if !permissionGranted {
                captureState = .requestingPermission
                statusDetail = "需要在「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」中允许 DJ Light Engine。授权后会自动继续。"
                log("未获得屏幕与系统音频录制权限，正在向系统申请…", .warning)
                _ = ScreenCaptureService.requestPermission()
                startPermissionPolling()
                return
            }
            captureState = .discovered
            statusDetail = "已发现 Rekordbox，准备连接音频…"
            log("已发现 Rekordbox（PID \(RekordboxMonitor.runningApplication(bundleID: config.rekordboxBundleID)?.processIdentifier ?? 0)）", .info)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.generation == gen, self.rekordboxRunning else { return }
                self.captureState = .connecting
                self.statusDetail = "正在通过 ScreenCaptureKit 连接 Rekordbox 音频…"
                self.startSCKCapture(generation: gen)
            }
        case .loopbackInput:
            startLoopbackCapture()
        }
    }

    private func startSCKCapture(generation gen: Int) {
        let bundleID = config.rekordboxBundleID
        // 同一 Bundle ID 可能有多个进程实例（如残留的后台进程），优先锁定当前正在运行的那个 PID
        let preferredPID = RekordboxMonitor.runningApplication(bundleID: bundleID)?.processIdentifier
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.capture.start(bundleID: bundleID, preferredPID: preferredPID)
                DispatchQueue.main.async { self.sckDidStart(generation: gen) }
            } catch {
                DispatchQueue.main.async { self.sckDidFail(error, generation: gen) }
            }
        }
    }

    private func sckDidStart(generation gen: Int) {
        guard gen == generation else {
            capture.stopFireAndForget()
            return
        }
        connectStartedAt = 0
        connectedAt = CACurrentMediaTime()
        reconnectAttempt = 0
        captureState = .connectedSilent
        statusDetail = "已连接 Rekordbox 音频流，等待音乐播放…"
        log("ScreenCaptureKit 音频流已启动（仅采集 Rekordbox 应用音频）", .success)
    }

    private func sckDidFail(_ error: Error, generation gen: Int) {
        guard gen == generation else { return }
        if let e = error as? ScreenCaptureError, case .permissionDenied = e {
            handlePermissionDenied()
            return
        }
        if ScreenCaptureService.isPermissionError(error) {
            handlePermissionDenied()
            return
        }
        if let e = error as? ScreenCaptureError, case .noApplication = e {
            log("可共享应用列表中暂时没有 Rekordbox，1.5 秒后重试", .warning)
            captureState = .reconnecting(max(1, reconnectAttempt + 1))
            scheduleReconnect(after: 1.5)
            return
        }
        captureState = .captureFailed(error.localizedDescription)
        statusDetail = "音频采集失败：\(error.localizedDescription)"
        log("音频采集失败：\(error.localizedDescription)", .error)
        scheduleReconnect(after: nil)
    }

    private func handlePermissionDenied() {
        permissionGranted = false
        connectStartedAt = 0   // 等待授权期间不计入「连接超时」，避免每 12 秒重试再报权限失败
        captureState = .requestingPermission
        statusDetail = "系统未授权「屏幕与系统音频录制」。请在系统设置中勾选 DJ Light Engine（授权后如未自动恢复，请点「重启应用」）。"
        log("屏幕与系统音频录制权限被拒绝或尚未生效", .warning)
        _ = ScreenCaptureService.requestPermission()
        startPermissionPolling()
    }

    private func startPermissionPolling() {
        permissionTimer?.invalidate()
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let granted = ScreenCaptureService.hasPermission()
            self.permissionGranted = granted
            if granted {
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
                self.log("已获得屏幕与系统音频录制权限", .success)
                if self.rekordboxRunning && self.config.autoMonitor {
                    self.reconnectAttempt = 0
                    self.beginConnect()
                }
            }
        }
        t.tolerance = 0.4
        RunLoop.main.add(t, forMode: .common)
        permissionTimer = t
    }

    private func startLoopbackCapture() {
        let uid = config.loopbackDeviceUID
        guard !uid.isEmpty,
              let device = AudioDeviceCatalog.list().first(where: { $0.uid == uid }) else {
            let msg = "未选择可用的回环输入设备。备用方案需安装 BlackHole 并在「音频 MIDI 设置」中创建多输出设备。"
            captureState = .captureFailed(msg)
            statusDetail = msg
            log(msg, .warning)
            return
        }
        captureState = .connecting
        statusDetail = "正在从回环输入设备「\(device.name)」读取音频…"
        do {
            try loopback.start(deviceUID: uid)
            connectStartedAt = 0
            connectedAt = CACurrentMediaTime()
            reconnectAttempt = 0
            captureState = .connectedSilent
            statusDetail = "已连接回环输入「\(device.name)」，等待音乐播放…"
            log("回环输入采集已启动：\(device.name)", .success)
        } catch {
            captureState = .captureFailed("回环输入启动失败：\(error.localizedDescription)")
            statusDetail = "回环输入启动失败：\(error.localizedDescription)"
            log("回环输入启动失败：\(error.localizedDescription)", .error)
        }
    }

    private func handleStreamStopped(_ error: Error?) {
        guard rekordboxRunning, config.autoMonitor else { return }
        if let error, ScreenCaptureService.isPermissionError(error) {
            handlePermissionDenied()
            return
        }
        let reason = error?.localizedDescription ?? "未知原因"
        log("音频流已停止：\(reason)", .warning)
        captureState = .audioInterrupted(reconnectAttempt)
        statusDetail = "音频流已停止：\(reason)"
        scheduleReconnect(after: nil)
    }

    private func scheduleReconnect(after delay: Double?) {
        guard rekordboxRunning, config.autoMonitor else { return }
        reconnectAttempt += 1
        let attempt = reconnectAttempt
        let d = delay ?? min(0.5 * pow(2.0, Double(attempt - 1)), 10.0)
        captureState = .reconnecting(attempt)
        statusDetail = String(format: "音频采集中断，%.1f 秒后进行第 %d 次重连…", d, attempt)
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reconnectNow() }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: work)
    }

    private func reconnectNow() {
        guard rekordboxRunning, config.autoMonitor else { return }
        log("正在重新连接音频（第 \(reconnectAttempt) 次尝试）…", .info)
        capture.stopFireAndForget()
        loopback.stop()
        pipeline.reset()
        generation += 1
        let gen = generation
        connectStartedAt = CACurrentMediaTime()
        awaitingFirstBuffer = true

        switch config.captureMode {
        case .screenCaptureKit:
            captureState = .reconnecting(reconnectAttempt)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.generation == gen, self.rekordboxRunning else { return }
                self.captureState = .connecting
                self.statusDetail = "正在重新建立 ScreenCaptureKit 音频流（第 \(self.reconnectAttempt) 次）…"
                self.startSCKCapture(generation: gen)
            }
        case .loopbackInput:
            startLoopbackCapture()
        }
    }

    /// 手动重试当前失败的采集
    func retryConnect() {
        guard config.autoMonitor else { return }
        reconnectWork?.cancel()
        reconnectAttempt = 0
        if rekordboxRunning {
            log("手动重试音频连接", .info)
            beginConnect()
        } else {
            monitor.evaluate()
            log("Rekordbox 当前未运行，等待启动后自动连接", .info)
        }
    }

    // MARK: - 看门狗

    private func startWatchdog() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.watchdogTick() }
        t.tolerance = 0.15
        RunLoop.main.add(t, forMode: .common)
        watchdogTimer = t
    }

    private func watchdogTick() {
        let now = CACurrentMediaTime()
        let snap = pipeline.snapshot()
        dspMs = snap.lastProcessMs

        // 兼容性测试窗口采样
        if scenarioTestActive != nil {
            if now - snap.lastBufferHostTime < 1.5 { scenarioSawBuffers = true }
            scenarioPeakDB = max(scenarioPeakDB, snap.features.rmsDB)
            scenarioTestRemaining = max(0, scenarioTestEnd - now)
            if now >= scenarioTestEnd { finishScenarioTest() }
        }

        guard rekordboxRunning, config.autoMonitor else { return }

        switch captureState {
        case .connectedSilent, .receivingMusic:
            // 刚连上时音频管线需要一点时间起流：连接后 4 秒内不判中断，之后要求至少每 1.6 秒有一个缓冲
            let graceOver = connectedAt > 0 && now > connectedAt + 4.0
            if graceOver && now - max(snap.lastBufferHostTime, connectedAt) > 1.6 {
                log("超过 1.6 秒未收到音频缓冲，判定为音频中断", .warning)
                captureState = .audioInterrupted(reconnectAttempt)
                scheduleReconnect(after: 0.6)
            } else {
                let loud = (now - snap.lastLoudHostTime) < 1.0 && snap.features.rmsDB > config.silenceThresholdDB
                if loud {
                    if captureState != .receivingMusic {
                        captureState = .receivingMusic
                        statusDetail = "正在接收 Rekordbox 音频"
                        reconnectAttempt = 0
                    }
                } else if captureState != .connectedSilent {
                    captureState = .connectedSilent
                    statusDetail = "已连接 Rekordbox，当前没有播放声音（灯光转为低亮度氛围）"
                }
            }
        case .connecting, .discovered, .reconnecting, .audioInterrupted:
            if connectStartedAt > 0 && now - connectStartedAt > 12 {
                log("连接超时（12 秒），重新建立音频流", .warning)
                scheduleReconnect(after: 0.5)
            }
        default:
            break
        }
    }

    // MARK: - 渲染循环

    private func startRenderTimer() {
        renderTimer?.cancel()
        let fps = max(15, min(60, config.fps))
        scheduledRenderFPS = fps
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: renderQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(Int(1000 / fps)), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.renderTick() }
        timer.resume()
        renderTimer = timer
        lastRenderTime = 0
    }

    private func restartRenderTimer() {
        startRenderTimer()
    }

    private func renderTick() {
        let now = CACurrentMediaTime()
        let dt: Double = lastRenderTime > 0 ? min(max(now - lastRenderTime, 0.001), 0.05) : 1.0 / Double(scheduledRenderFPS)
        lastRenderTime = now

        let snap = pipeline.snapshot()
        var frame: [RGB]
        var scene = redScene
        var standby = standbyActive
        var profileID = genreProfileID
        var profileName = genreProfileName
        var gState = genreState
        var gDetail = genreStateDetail
        if now < testPatternUntil {
            frame = testPatternFrame(time: now)
        } else {
            let input = RenderInput(time: now, dt: Float(dt), features: snap.features, beat: snap.beat, section: snap.section)
            frame = genreEngine.render(input)
            scene = genreEngine.legacyActiveScene ?? .bloodFlow
            standby = genreEngine.isStandbyActive
            profileID = genreEngine.activeProfile.id
            profileName = genreEngine.activeProfile.displayName
            gState = genreEngine.state
            gDetail = genreEngine.stateDetail
        }
        // 一键熄灯：直接输出全黑帧（仍然走限流 / DDP，把黑帧发给控制器）
        if renderBlackout {
            frame = [RGB](repeating: .black, count: frame.count)
        }

        let cfg = renderSettings
        var report = PowerReport()
        report.budgetAmps = cfg.powerBudgetAmps
        var sendFPS: Double = 0
        if !cfg.wledHost.isEmpty {
            report = PowerLimiter.apply(to: &frame, config: cfg)
            // 自适应抽帧：目标 30 FPS 渲染；发送耗时过高或发送出错就降档，网络恢复后逐级回到全帧发送
            sendTick += 1
            if sendTick >= sendStride {
                sendTick = 0
                let t0 = CACurrentMediaTime()
                let errorsBefore = transport.sendErrors
                transport.send(frame: frame)
                let sendDuration = CACurrentMediaTime() - t0
                let failed = transport.sendErrors > errorsBefore
                if failed || sendDuration > 0.008 {
                    lastSendProblem = now
                    if sendStride < 4 { sendStride += 1 }
                } else if sendStride > 1 && now - lastSendProblem > 4.0 && now - lastRecoverAt > 1.5 {
                    sendStride -= 1
                    lastRecoverAt = now
                }
            }
            sendFPS = Double(scheduledRenderFPS) / Double(sendStride)
        } else {
            report.estimatedAmps = PowerLimiter.estimateAmps(frame: frame, milliampsPerChannel: cfg.milliampsPerChannel)
            report.estimatedWatts = report.estimatedAmps * cfg.psuVoltage
            report.scale = 1
            report.limited = false
        }

        // 帧率统计
        fpsWindowFrames += 1
        if fpsWindowStart == 0 { fpsWindowStart = now }
        if now - fpsWindowStart >= 1.0 {
            measuredFPS = Double(fpsWindowFrames) / (now - fpsWindowStart)
            fpsWindowFrames = 0
            fpsWindowStart = now
        }

        renderTickCounter += 1
        let publishStride = max(1, scheduledRenderFPS / 15)
        if renderTickCounter % publishStride == 0 {
            let preview = downsample(frame, to: 96)
            let packets = transport.packetsSent
            let fps = measuredFPS
            DispatchQueue.main.async { [weak self] in
                self?.publishRenderSnapshot(preview: preview, report: report, snapshot: snap, packets: packets, fps: fps, scene: scene, standby: standby, sendFPS: sendFPS, profileID: profileID, profileName: profileName, genreState: gState, genreDetail: gDetail)
            }
        }
    }

    private func downsample(_ frame: [RGB], to count: Int) -> [RGB] {
        guard !frame.isEmpty, count > 0 else { return [] }
        let n = min(count, frame.count)
        var out: [RGB] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let idx = Int(Double(i) * Double(frame.count - 1) / Double(max(n - 1, 1)))
            out.append(frame[idx])
        }
        return out
    }

    private func publishRenderSnapshot(preview: [RGB], report: PowerReport, snapshot: AnalysisPipeline.Snapshot, packets: UInt64, fps: Double, scene: RedScene, standby: Bool, sendFPS: Double, profileID: GenreID, profileName: String, genreState: GenreState, genreDetail: String) {
        previewFrame = preview
        power = report
        features = snapshot.features
        bpm = snapshot.beat.bpm
        beatConfidence = snapshot.beat.confidence
        beatPhase = snapshot.beat.phase
        barPhase = snapshot.beat.barPhase
        beatStable = snapshot.beat.isStable
        beatLocked = snapshot.beat.locked
        beatDrift = snapshot.beat.tempoDrift
        beatCount = snapshot.beat.beatCount
        halfCandidate = snapshot.beat.halfCandidate
        doubleCandidate = snapshot.beat.doubleCandidate
        section = snapshot.section
        redScene = scene
        standbyActive = standby
        genreProfileID = profileID
        genreProfileName = profileName
        self.genreState = genreState
        genreStateDetail = genreDetail
        ddpSendFPS = sendFPS
        packetsSent = packets
        renderFPS = fps

        let e = max(0, min(1, (snapshot.features.rmsDB + 50) / 40))
        energyHistory.append(e)
        if energyHistory.count > 120 { energyHistory.removeFirst(energyHistory.count - 120) }
    }

    private func testPatternFrame(time: CFTimeInterval) -> [RGB] {
        let n = renderSettings.ledCount
        var out = [RGB](repeating: .black, count: n)
        let t = time * 1.5
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let hue = Float((Double(x) * 1.0 + t).truncatingRemainder(dividingBy: 1.0))
            out[i] = .hsv(hue, 1.0, 0.8)
        }
        return out
    }

    /// 在灯带上显示 3 秒彩虹测试图案（用于确认 DDP → WLED → 灯带链路）
    func showTestPattern() {
        guard !config.wledHost.isEmpty else {
            log("尚未配置 WLED 地址，无法发送测试图案", .warning)
            return
        }
        renderQueue.async { [weak self] in
            self?.testPatternUntil = CACurrentMediaTime() + 3.0
        }
        log("已向 WLED 发送 3 秒彩虹测试图案", .info)
    }

    // MARK: - 灯光控制（2.0：Genre Profile + Auto Lighting；Tech House 兼容旧 RED 控制）

    /// Auto Lighting ON：当前 Profile 自动处理 Groove / Build / Break / Drop
    func setAutoMode() {
        guard !config.genre.autoLighting || config.red.mode != .auto else { return }
        config.genre.autoLighting = true
        config.red.mode = .auto
        log("AUTO LIGHTING：ON · \(genreProfileName) 自动处理 Groove / Build / Break / Drop", .info)
    }

    /// Auto Lighting OFF（MANUAL）：Tech House 锁定手动场景；其它风格锁定 GROOVE
    func enterManualMode() {
        guard config.genre.autoLighting || config.red.mode != .manual else { return }
        config.genre.autoLighting = false
        if config.genre.activeGenre == .techHouse {
            let cur = redScene
            config.red.manualScene = cur.isStandbyOnly ? .redPulse : cur
            config.red.mode = .manual
            log("Auto Lighting：OFF · MANUAL · \(config.red.manualScene.title)", .info)
        } else {
            log("Auto Lighting：OFF · \(genreProfileName) 锁定 GROOVE", .info)
        }
    }

    /// 兼容旧“灯光场景”页：选中某个 RED 场景 = 切回 Tech House + 关闭 Auto Lighting + 锁定该场景
    func setManualScene(_ scene: RedScene) {
        config.genre.activeGenre = .techHouse
        config.genre.autoLighting = false
        config.red.mode = .manual
        config.red.manualScene = scene
        log("MANUAL · \(scene.title)（Tech House 经典场景）", .info)
    }

    func selectStandby(_ style: StandbyStyle) {
        config.red.standby = style
        log("Tech House 待机风格：\(style.displayName)", .info)
    }

    /// 一键应用某个音乐风格 Profile（不重连音频 / WLED，不重启；由 GenreEngine 平滑过渡）
    func applyGenre(_ id: GenreID) {
        if id == .custom {
            if config.genre.activeCustomProfile == nil {
                // 没有任何自定义 Profile：用当前草稿创建一个
                var p = customDraft.sanitized()
                if p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p.name = "My Custom" }
                upsertCustomProfile(p)
                return
            }
            if let c = config.genre.activeCustomProfile { customDraft = c }
        }
        guard config.genre.activeGenre != id else { return }
        config.genre.activeGenre = id
        // 从 RED 手动场景切到其它风格时，恢复 Auto Lighting
        if id != .techHouse && !config.genre.autoLighting {
            config.genre.autoLighting = true
            config.red.mode = .auto
        }
        let name = id == .custom ? (config.genre.activeCustomProfile?.name ?? "CUSTOM") : id.displayName
        log("风格 Profile → \(name)（\(id.keywords)）", .success)
    }

    /// Auto Lighting 开关（Genre Studio 顶部开关）
    func setAutoLighting(_ on: Bool) {
        if on { setAutoMode() } else { enterManualMode() }
    }

    // MARK: - 自定义 Profile

    func draftBinding<T>(_ kp: WritableKeyPath<CustomGenreProfile, T>) -> Binding<T> {
        Binding(
            get: { [weak self] in self?.customDraft[keyPath: kp] ?? CustomGenreProfile()[keyPath: kp] },
            set: { [weak self] v in self?.customDraft[keyPath: kp] = v }
        )
    }

    /// 载入某个自定义 Profile 到编辑草稿
    func loadCustomDraft(_ id: UUID) {
        if let p = config.genre.customProfiles.first(where: { $0.id == id }) {
            customDraft = p
        }
    }

    /// 新建空白草稿
    func newCustomDraft() {
        var d = CustomGenreProfile()
        var i = config.genre.customProfiles.count + 1
        let names = Set(config.genre.customProfiles.map { $0.name })
        while names.contains("Custom \(i)") { i += 1 }
        d.name = "Custom \(i)"
        customDraft = d
    }

    /// 保存草稿（新增或覆盖同名 id）并设为当前风格
    func saveCustomDraft() {
        var p = customDraft.sanitized()
        if p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p.name = "My Custom" }
        upsertCustomProfile(p)
    }

    func upsertCustomProfile(_ raw: CustomGenreProfile) {
        var p = raw.sanitized()
        if let idx = config.genre.customProfiles.firstIndex(where: { $0.id == p.id }) {
            config.genre.customProfiles[idx] = p
        } else {
            if config.genre.customProfiles.count >= CustomGenreProfile.maxProfiles {
                config.genre.customProfiles.removeFirst()
            }
            config.genre.customProfiles.append(p)
        }
        config.genre.selectedCustomID = p.id
        config.genre.activeGenre = .custom
        customDraft = p
        log("自定义 Profile 已保存：\(p.name)（模板 \(p.template.displayName)）", .success)
    }

    func deleteCustomProfile(_ id: UUID) {
        guard let idx = config.genre.customProfiles.firstIndex(where: { $0.id == id }) else { return }
        let name = config.genre.customProfiles[idx].name
        config.genre.customProfiles.remove(at: idx)
        if config.genre.selectedCustomID == id {
            config.genre.selectedCustomID = config.genre.customProfiles.first?.id
        }
        if config.genre.activeGenre == .custom && config.genre.customProfiles.isEmpty {
            config.genre.activeGenre = .techHouse
            log("已删除自定义 Profile：\(name)（没有剩余自定义，切回 TECH HOUSE）", .info)
        } else {
            log("已删除自定义 Profile：\(name)", .info)
        }
    }

    /// 一键熄灯 / 恢复（运行态，不写入配置）
    func toggleBlackout() {
        blackout.toggle()
        let on = blackout
        renderQueue.async { [weak self] in self?.renderBlackout = on }
        log(on ? "一键熄灯：已切断灯光输出" : "已解除熄灯：灯光恢复输出", on ? .warning : .success)
    }

    // MARK: - WLED

    private func startWLEDPolling() {
        let t = Timer(timeInterval: 10.0, repeats: true) { [weak self] _ in self?.refreshWLED() }
        t.tolerance = 2.0
        RunLoop.main.add(t, forMode: .common)
        wledPollTimer = t
    }

    func refreshWLED() {
        let host = WLEDClient.normalizeHost(config.wledHost)
        guard !host.isEmpty else {
            wledOnline = false
            wledSnapshot = nil
            wledStatusText = "未配置 WLED 地址"
            return
        }
        if wledRefreshInFlight { return }
        wledRefreshInFlight = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let snap = try await WLEDClient.fetchSnapshot(host: host)
                DispatchQueue.main.async {
                    self.wledRefreshInFlight = false
                    self.wledOnline = true
                    self.wledSnapshot = snap
                    self.wledLastError = nil
                    self.lastWLEDRefresh = Date()
                    self.wledStatusText = "在线 · WLED \(snap.firmware) · \(snap.ledCount) 像素"
                }
            } catch {
                DispatchQueue.main.async {
                    self.wledRefreshInFlight = false
                    self.wledOnline = false
                    self.wledLastError = error.localizedDescription
                    self.wledStatusText = "离线：\(error.localizedDescription)"
                }
            }
        }
    }

    func useDiscoveredWLED(_ device: WLEDDiscovery.Device) {
        config.wledHost = device.host
        log("选择 WLED 设备：\(device.name)（\(device.host)）", .info)
    }

    /// 把控制器报告的像素数同步到配置
    func syncLEDCountFromWLED() {
        guard let snap = wledSnapshot, snap.ledCount > 0 else { return }
        config.ledCount = min(max(snap.ledCount, 1), config.maxSupportedLEDs)
        log("已按控制器像素数同步：\(config.ledCount) 像素", .success)
    }

    // MARK: - 首次配置向导

    /// 从设置页重新打开向导（不清除已有配置）
    func openSetupWizard() {
        setupWizard = SetupWizardState()
        setupWizard.hostDraft = config.wledHost
        setupProbeInFlight = false
        showSetupWizard = true
    }

    func closeSetupWizard() {
        // 中途关闭 = 稍后再说：本次运行不再自动弹出，但下次启动仍会提示（firstRunCompleted 仍为 false）
        showSetupWizard = false
        log("首次配置向导已暂缓，可在「设置」页重新打开", .info)
    }

    /// 向导专用的配置 Binding（草稿字段不走 config 自动保存，完成时统一写入）
    func setSetupHostDraft(_ v: String) {
        setupWizard.hostDraft = v
        if setupWizard.probeSucceeded { setupWizard.probeSucceeded = false; setupWizard.probeMessage = "" }
    }

    func setupWizardNext() {
        let leaving = setupWizard.step
        if leaving == .manualIP {
            let host = SetupWizardRules.normalizeHost(setupWizard.hostDraft)
            if SetupWizardRules.isValidHost(host) {
                config.wledHost = host
                setupWizard.hostDraft = host
            }
        }
        guard setupWizard.goNext(config: config) else { return }
        if leaving == .manualIP && !config.wledHost.isEmpty && !setupWizard.probeSucceeded {
            setupWizardProbe()
        }
    }

    func setupWizardBack() {
        _ = setupWizard.goBack()
    }

    func setupWizardSkip() {
        setupWizard.skipCurrent()
        setupWizardNext()
    }

    /// 读取 WLED 设备信息，确认网络连通、固件版本与灯珠数
    func setupWizardProbe() {
        let host = SetupWizardRules.normalizeHost(setupWizard.hostDraft)
        guard SetupWizardRules.isValidHost(host) else {
            setupWizard.probeSucceeded = false
            setupWizard.probeMessage = "地址格式不正确：请填 IP（如 192.168.1.50）或主机名（如 wled.local）"
            return
        }
        setupProbeInFlight = true
        setupWizard.probeMessage = "正在连接 \(host)…"
        config.wledHost = host
        Task { [weak self] in
            guard let self else { return }
            do {
                let snap = try await WLEDClient.fetchSnapshot(host: host)
                DispatchQueue.main.async {
                    self.setupProbeInFlight = false
                    self.setupWizard.probeSucceeded = true
                    self.setupWizard.probeMessage = "已连接：\(snap.name.isEmpty ? "WLED" : snap.name) · WLED \(snap.firmware) · \(snap.ledCount) 像素 · \(snap.ledTypeName)"
                    self.wledOnline = true
                    self.wledSnapshot = snap
                    self.wledLastError = nil
                    self.lastWLEDRefresh = Date()
                    self.wledStatusText = "在线 · WLED \(snap.firmware) · \(snap.ledCount) 像素"
                    self.config.wledDeviceName = snap.name
                    self.config.wledVerified = true
                    self.config.ledCount = SetupWizardRules.clampPixels(snap.ledCount > 0 ? snap.ledCount : self.config.ledCount, max: self.config.maxSupportedLEDs)
                    self.log("向导：WLED 连接成功 \(host)（\(snap.name)，\(snap.ledCount) 像素）", .success)
                }
            } catch {
                DispatchQueue.main.async {
                    self.setupProbeInFlight = false
                    self.setupWizard.probeSucceeded = false
                    self.setupWizard.probeMessage = "连接失败：\(error.localizedDescription)。请确认控制器已上电、和这台 Mac 在同一 Wi-Fi、固件为 WLED 0.13+。"
                    self.wledOnline = false
                    self.wledLastError = error.localizedDescription
                    self.wledStatusText = "离线：\(error.localizedDescription)"
                }
            }
        }
    }

    /// 向导中选择灯带型号（写入推荐电压 / 每米灯珠 / 颜色模式与顺序 / 电流估算）
    func setupWizardApplyChipset(_ chipset: LEDChipset) {
        var c = config
        SetupWizardRules.applyChipset(chipset, to: &c)
        config = c
    }

    func setupWizardApplyPreset(_ preset: SetupHardwarePreset) {
        var c = config
        SetupWizardRules.applyPreset(preset, to: &c)
        config = c
    }

    /// 向导中采用控制器上报的灯珠数量
    func setupWizardUseControllerPixels() {
        syncLEDCountFromWLED()
    }

    /// 完成向导：写入 firstRunCompleted 并立即保存（只写本机配置文件）
    func completeSetupWizard() {
        var c = config
        SetupWizardRules.finalize(&c)
        config = c
        showSetupWizard = false
        saveConfigNow()
        let host = c.wledHost.isEmpty ? "未配置 WLED（可稍后在设备页配置）" : "\(c.wledHost):\(Int(c.wledPort))"
        log("首次配置向导完成：\(c.ledChipset.shortName) · \(c.ledCount) 像素 · \(c.ledColorMode.displayName) · 亮度上限 \(Int(c.red.masterBrightness * 100))% · \(host)", .success)
    }

    // MARK: - 诊断

    func runDiagnostics() {
        diagnostics = DiagnosticsCollector.collect(
            config: config,
            rekordboxRunning: rekordboxRunning,
            captureState: captureState,
            wledStatus: wledStatusText,
            scenarioResults: scenarioResults
        )
    }

    func exportDiagnostics() {
        runDiagnostics()
        guard let text = diagnostics?.text else { return }
        let dir = AppPaths.supportDirectory.appendingPathComponent("reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("diagnostics-\(df.string(from: Date())).md")
        try? text.write(to: url, atomically: true, encoding: .utf8)
        log("诊断报告已导出：\(url.path)", .success)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openScreenRecordingSettings() {
        ScreenCaptureService.openSystemSettings()
    }

    /// 权限生效/异常恢复：重启本应用（macOS 屏幕录制权限变更后通常需要重启进程）
    func relaunchApp() {
        saveConfigNow()
        let url = Bundle.main.bundleURL
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.terminate(nil)
        }
    }

    // MARK: - 兼容性测试

    func startScenarioTest(_ id: String) {
        guard scenarioTestActive == nil else { return }
        switch captureState {
        case .receivingMusic, .connectedSilent:
            break
        default:
            log("请先让采集状态进入「已连接 / 正在接收音乐」再开始兼容性测试（当前：\(captureState.title)）", .warning)
            return
        }
        scenarioTestActive = id
        scenarioTestEnd = CACurrentMediaTime() + 6.0
        scenarioTestRemaining = 6.0
        scenarioSawBuffers = false
        scenarioPeakDB = -120
        log("开始兼容性测试 \(id)：请让 Rekordbox 播放音乐（6 秒）", .info)
    }

    private func finishScenarioTest() {
        guard let id = scenarioTestActive else { return }
        let passed = scenarioSawBuffers && scenarioPeakDB > -40
        let detail: String
        if !scenarioSawBuffers {
            detail = "未收到音频缓冲（采集链路失败）"
        } else if scenarioPeakDB <= -40 {
            detail = String(format: "收到音频流但未检测到播放信号（峰值 %.1f dBFS）", scenarioPeakDB)
        } else {
            detail = String(format: "捕获到音频，峰值 %.1f dBFS", scenarioPeakDB)
        }
        scenarioResults[id] = ScenarioResult(id: id, passed: passed, detail: detail, date: Date(), peakDB: scenarioPeakDB, buffersSeen: scenarioSawBuffers)
        ScenarioStore.save(scenarioResults)
        scenarioTestActive = nil
        log("兼容性测试 \(id)：\(passed ? "通过" : "未通过") — \(detail)", passed ? .success : .warning)
    }

    // MARK: - 日志

    private func openLogFile() {
        try? FileManager.default.createDirectory(at: AppPaths.supportDirectory, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: AppPaths.logURL.path) {
            FileManager.default.createFile(atPath: AppPaths.logURL.path, contents: nil)
        }
        logFileHandle = try? FileHandle(forWritingTo: AppPaths.logURL)
        logFileHandle?.seekToEndOfFile()
    }

    func log(_ message: String, _ level: LogLevel = .info) {
        let entry = LogEntry(time: Date(), level: level, message: message)
        if Thread.isMainThread {
            appendLog(entry)
        } else {
            DispatchQueue.main.async { [weak self] in self?.appendLog(entry) }
        }
    }

    private func appendLog(_ entry: LogEntry) {
        logs.append(entry)
        if logs.count > 500 { logs.removeFirst(logs.count - 500) }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "[\(df.string(from: entry.time))] [\(entry.level.rawValue.uppercased())] \(entry.message)\n"
        if let data = line.data(using: .utf8) {
            logFileHandle?.write(data)
        }
    }
}