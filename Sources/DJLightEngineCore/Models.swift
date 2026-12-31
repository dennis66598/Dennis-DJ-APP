import Foundation

// MARK: - 频段配置

public struct BandRange: Codable, Equatable, Sendable {
    /// 频段下限（Hz）
    public var low: Float
    /// 频段上限（Hz）
    public var high: Float

    public init(low: Float, high: Float) {
        self.low = low
        self.high = high
    }
}

public struct BandConfig: Codable, Equatable, Sendable {
    public var sub: BandRange
    public var bass: BandRange
    public var mid: BandRange
    public var high: BandRange

    public init(
        sub: BandRange = .init(low: 20, high: 60),
        bass: BandRange = .init(low: 60, high: 250),
        mid: BandRange = .init(low: 250, high: 4000),
        high: BandRange = .init(low: 4000, high: 20000)
    ) {
        self.sub = sub
        self.bass = bass
        self.mid = mid
        self.high = high
    }
}

// MARK: - 音频特征帧

/// 每个分析帧（hop）产出的音频特征。所有 0..1 的归一化值都以 `noiseFloorDB` 为 0 点。
public struct AudioFeatures: Sendable {
    /// 音频时间轴（秒），由分析器按 hop 累加，不依赖墙钟。
    public var time: Double = 0
    /// 线性 RMS（0..1）
    public var rms: Float = 0
    /// dBFS
    public var rmsDB: Float = -120
    /// 峰值绝对值（0..1）
    public var peak: Float = 0
    /// 归一化频段能量 0..1
    public var sub: Float = 0
    public var bass: Float = 0
    public var mid: Float = 0
    public var high: Float = 0
    /// 频段 dBFS 原始值
    public var subDB: Float = -100
    public var bassDB: Float = -100
    public var midDB: Float = -100
    public var highDB: Float = -100
    /// 频谱通量（自适应归一化 0..1），用于瞬态/节拍
    public var flux: Float = 0
    /// 低频（<300Hz）通量，突出 Kick
    public var lowFlux: Float = 0
    /// 频段重心 0..1（相对 Nyquist）
    public var centroid: Float = 0
    /// 频谱摘要（64 个对数间隔 bin，用于 UI）
    public var spectrum: [Float] = []
    /// 静音判定（分析器层，基于 RMS 阈值）
    public var isSilent: Bool = true
    /// 瞬态强度 0..1（通量相对基线）
    public var transient: Float = 0

    public init() {}
}

// MARK: - 节拍状态

public struct BeatState: Sendable, Equatable {
    /// 估算 BPM（0 表示未锁定）
    public var bpm: Double = 0
    /// 节拍置信度 0..1
    public var confidence: Float = 0
    /// 当前拍内相位 0..1（0 为拍点）
    public var phase: Double = 0
    /// 累计检测到的拍数
    public var beatCount: Int = 0
    /// 4/4 小节内拍序号 0..3
    public var barPhase: Int = 0
    /// 连续节拍是否稳定
    public var isStable: Bool = false
    /// Half-time 候选
    public var halfCandidate: Double = 0
    /// Double-time 候选
    public var doubleCandidate: Double = 0
    /// 本帧是否恰好经过一个拍点
    public var beatJustOccurred: Bool = false
    /// 距上一个拍点的秒数
    public var timeSinceLastBeat: Double = 0
    /// 与慢速基线的速度漂移（BPM）
    public var tempoDrift: Double = 0
    /// 是否已锁定节拍
    public var locked: Bool = false

    public init() {}
}

// MARK: - 音乐段落

public enum MusicSection: String, Codable, Sendable, CaseIterable {
    case idle
    case ambient
    case groove
    case buildUp
    case drop
    case breakSection
    case transition

    public var displayName: String {
        switch self {
        case .idle: return "无音乐（待机）"
        case .ambient: return "Ambient 氛围"
        case .groove: return "Groove 律动"
        case .buildUp: return "Build Up 蓄力"
        case .drop: return "Drop 爆发"
        case .breakSection: return "Break 间奏"
        case .transition: return "Transition 转场"
        }
    }
}

public struct SectionState: Sendable, Equatable {
    public var section: MusicSection = .idle
    /// 进入当前段落后的持续时间（秒）
    public var timeInSection: Double = 0
    /// 整体强度 0..1（由短期响度归一化）
    public var intensity: Float = 0
    /// Build Up 进度 0..1
    public var buildProgress: Float = 0
    /// Drop 进入脉冲 1 → 0 衰减
    public var dropPulse: Float = 0

    public init() {}
}

// MARK: - 灯光颜色

public struct RGB: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float

    public init(r: Float = 0, g: Float = 0, b: Float = 0) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let black = RGB()

    @inline(__always)
    public static func lerp(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
        let k = min(max(t, 0), 1)
        return RGB(
            r: a.r + (b.r - a.r) * k,
            g: a.g + (b.g - a.g) * k,
            b: a.b + (b.b - a.b) * k
        )
    }

    /// h: 0..1, s: 0..1, v: 0..1
    @inline(__always)
    public static func hsv(_ h: Float, _ s: Float, _ v: Float) -> RGB {
        let hh = (h - floor(h)) * 6.0
        let ss = min(max(s, 0), 1)
        let vv = min(max(v, 0), 1)
        let c = vv * ss
        let x = c * (1 - abs(hh.truncatingRemainder(dividingBy: 2) - 1))
        let m = vv - c
        var r: Float = 0, g: Float = 0, b: Float = 0
        switch Int(hh) % 6 {
        case 0: r = c; g = x; b = 0
        case 1: r = x; g = c; b = 0
        case 2: r = 0; g = c; b = x
        case 3: r = 0; g = x; b = c
        case 4: r = x; g = 0; b = c
        default: r = c; g = 0; b = x
        }
        return RGB(r: r + m, g: g + m, b: b + m)
    }

    @inline(__always)
    public func scaled(_ k: Float) -> RGB {
        RGB(r: r * k, g: g * k, b: b * k)
    }

    @inline(__always)
    public func clamped() -> RGB {
        RGB(r: min(max(r, 0), 1), g: min(max(g, 0), 1), b: min(max(b, 0), 1))
    }
}

// MARK: - 采集状态

public enum CaptureState: Equatable, Sendable {
    /// Rekordbox 未启动
    case rekordboxNotRunning
    /// 正在等待 Rekordbox（监控运行中）
    case waitingForRekordbox
    /// 已发现 Rekordbox
    case discovered
    /// 正在申请音频采集权限
    case requestingPermission
    /// 正在连接音频
    case connecting
    /// 已连接但暂无声音
    case connectedSilent
    /// 正在接收音乐
    case receivingMusic
    /// 音频中断（第 n 次）
    case audioInterrupted(Int)
    /// 音频采集失败
    case captureFailed(String)
    /// 正在重新连接（第 n 次）
    case reconnecting(Int)

    public var title: String {
        switch self {
        case .rekordboxNotRunning: return "Rekordbox 未启动"
        case .waitingForRekordbox: return "正在等待 Rekordbox"
        case .discovered: return "已发现 Rekordbox"
        case .requestingPermission: return "正在申请音频采集权限"
        case .connecting: return "正在连接音频"
        case .connectedSilent: return "已连接 · 暂无声音"
        case .receivingMusic: return "正在接收音乐"
        case .audioInterrupted: return "音频中断"
        case .captureFailed: return "音频采集失败"
        case .reconnecting: return "正在重新连接"
        }
    }

    public var isActive: Bool {
        switch self {
        case .connectedSilent, .receivingMusic: return true
        default: return false
        }
    }
}

// MARK: - 采集模式

public enum CaptureMode: String, Codable, Sendable, CaseIterable {
    case screenCaptureKit
    case loopbackInput

    public var displayName: String {
        switch self {
        case .screenCaptureKit: return "ScreenCaptureKit 应用级采集（推荐）"
        case .loopbackInput: return "虚拟声卡回环输入（备用）"
        }
    }
}

// MARK: - 场景调参

public struct SceneSettings: Codable, Equatable, Sendable {
    /// 全局亮度上限 0..1
    public var masterBrightness: Float = 0.85
    public var ambientIntensity: Float = 1.0
    public var grooveIntensity: Float = 1.0
    public var buildUpIntensity: Float = 1.0
    public var dropIntensity: Float = 1.0
    public var breakIntensity: Float = 1.0
    public var transitionIntensity: Float = 1.0

    public init() {}

    public func intensity(for section: MusicSection) -> Float {
        switch section {
        case .idle, .ambient: return ambientIntensity
        case .groove: return grooveIntensity
        case .buildUp: return buildUpIntensity
        case .drop: return dropIntensity
        case .breakSection: return breakIntensity
        case .transition: return transitionIntensity
        }
    }
}

// MARK: - 完整配置

public struct AppConfig: Codable, Equatable, Sendable {
    // WLED / DDP
    public var wledHost: String = ""
    public var wledPort: UInt16 = 4048
    /// WLED 是否由用户勾选为“已验证”
    public var wledVerified: Bool = false
    public var wledDeviceName: String = ""

    // 灯带
    public var ledCount: Int = 180
    public var ledsPerMeter: Int = 60
    public var maxSupportedLEDs: Int = 300
    /// 首次配置向导是否已完成（每台机器本地保存，全新安装为 false）
    public var firstRunCompleted: Bool = false
    /// 灯带型号（向导/设备页记录；实际 LED 类型仍需在 WLED 固件中设置一致）
    public var ledChipset: LEDChipset = .ws2815
    /// RGB 或 RGBW（当前 DDP 实时输出为 3 通道 RGB；RGBW 记录为偏好并给出说明）
    public var ledColorMode: LEDColorMode = .rgb
    /// 颜色顺序（需与 WLED 固件配置一致，否则红绿会互换）
    public var ledColorOrder: LEDColorOrder = .grb

    // 电源
    public var psuRatedWatts: Float = 138
    public var psuRatedAmps: Float = 11.5
    public var psuVoltage: Float = 12
    public var psuReservePercent: Float = 80
    /// 单个通道满亮电流（mA）。WS2815 保守取 15mA。
    public var milliampsPerChannel: Float = 15

    // 引擎
    public var fps: Int = 30
    public var captureMode: CaptureMode = .screenCaptureKit
    public var loopbackDeviceUID: String = ""
    public var rekordboxBundleID: String = "com.pioneerdj.rekordboxdj"
    public var autoMonitor: Bool = true
    public var launchAtLogin: Bool = false

    // 分析
    public var bands: BandConfig = BandConfig()
    public var noiseFloorDB: Float = -65
    public var silenceThresholdDB: Float = -45
    public var beat: BeatConfig = BeatConfig()
    /// 旧版场景强度（保留字段以兼容旧配置文件，RED 引擎改用 `red`）
    public var scene: SceneSettings = SceneSettings()
    /// RED PSYCHEDELIC 场景引擎参数（Tech House 内置 Profile 复用；同时作为 Genre 引擎的共享参数）
    public var red: RedEngineSettings = RedEngineSettings()
    /// 2.0 · Genre Lighting Profiles（当前风格 / Auto Lighting / 自定义 Profile 持久化）
    public var genre: GenreEngineSettings = GenreEngineSettings()

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case wledHost, wledPort, wledVerified, wledDeviceName
        case ledCount, ledsPerMeter, maxSupportedLEDs
        case firstRunCompleted, ledChipset, ledColorMode, ledColorOrder
        case psuRatedWatts, psuRatedAmps, psuVoltage, psuReservePercent, milliampsPerChannel
        case fps, captureMode, loopbackDeviceUID, rekordboxBundleID, autoMonitor, launchAtLogin
        case bands, noiseFloorDB, silenceThresholdDB, beat, scene, red, genre
    }

    /// 兼容解码：旧版 config.json 没有 `red` 字段，个别字段缺失时按默认值补齐，绝不丢弃已有配置。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig()
        wledHost = try c.decodeIfPresent(String.self, forKey: .wledHost) ?? d.wledHost
        wledPort = try c.decodeIfPresent(UInt16.self, forKey: .wledPort) ?? d.wledPort
        wledVerified = try c.decodeIfPresent(Bool.self, forKey: .wledVerified) ?? d.wledVerified
        wledDeviceName = try c.decodeIfPresent(String.self, forKey: .wledDeviceName) ?? d.wledDeviceName
        ledCount = try c.decodeIfPresent(Int.self, forKey: .ledCount) ?? d.ledCount
        ledsPerMeter = try c.decodeIfPresent(Int.self, forKey: .ledsPerMeter) ?? d.ledsPerMeter
        maxSupportedLEDs = try c.decodeIfPresent(Int.self, forKey: .maxSupportedLEDs) ?? d.maxSupportedLEDs
        firstRunCompleted = (try? c.decodeIfPresent(Bool.self, forKey: .firstRunCompleted)) ?? d.firstRunCompleted
        ledChipset = (try? c.decodeIfPresent(LEDChipset.self, forKey: .ledChipset)) ?? d.ledChipset
        ledColorMode = (try? c.decodeIfPresent(LEDColorMode.self, forKey: .ledColorMode)) ?? d.ledColorMode
        ledColorOrder = (try? c.decodeIfPresent(LEDColorOrder.self, forKey: .ledColorOrder)) ?? d.ledColorOrder
        psuRatedWatts = try c.decodeIfPresent(Float.self, forKey: .psuRatedWatts) ?? d.psuRatedWatts
        psuRatedAmps = try c.decodeIfPresent(Float.self, forKey: .psuRatedAmps) ?? d.psuRatedAmps
        psuVoltage = try c.decodeIfPresent(Float.self, forKey: .psuVoltage) ?? d.psuVoltage
        psuReservePercent = try c.decodeIfPresent(Float.self, forKey: .psuReservePercent) ?? d.psuReservePercent
        milliampsPerChannel = try c.decodeIfPresent(Float.self, forKey: .milliampsPerChannel) ?? d.milliampsPerChannel
        fps = try c.decodeIfPresent(Int.self, forKey: .fps) ?? d.fps
        captureMode = try c.decodeIfPresent(CaptureMode.self, forKey: .captureMode) ?? d.captureMode
        loopbackDeviceUID = try c.decodeIfPresent(String.self, forKey: .loopbackDeviceUID) ?? d.loopbackDeviceUID
        rekordboxBundleID = try c.decodeIfPresent(String.self, forKey: .rekordboxBundleID) ?? d.rekordboxBundleID
        autoMonitor = try c.decodeIfPresent(Bool.self, forKey: .autoMonitor) ?? d.autoMonitor
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
        bands = try c.decodeIfPresent(BandConfig.self, forKey: .bands) ?? d.bands
        noiseFloorDB = try c.decodeIfPresent(Float.self, forKey: .noiseFloorDB) ?? d.noiseFloorDB
        silenceThresholdDB = try c.decodeIfPresent(Float.self, forKey: .silenceThresholdDB) ?? d.silenceThresholdDB
        beat = try c.decodeIfPresent(BeatConfig.self, forKey: .beat) ?? d.beat
        scene = try c.decodeIfPresent(SceneSettings.self, forKey: .scene) ?? d.scene
        red = (try? c.decodeIfPresent(RedEngineSettings.self, forKey: .red)) ?? d.red
        // 1.x 配置没有 genre 字段：补默认（activeGenre = techHouse / autoLighting = true），旧字段一个不丢
        genre = (try? c.decodeIfPresent(GenreEngineSettings.self, forKey: .genre)) ?? d.genre
    }

    public var stripMeters: Double {
        guard ledsPerMeter > 0 else { return 0 }
        return Double(ledCount) / Double(ledsPerMeter)
    }

    public var powerBudgetAmps: Float {
        psuRatedAmps * min(max(psuReservePercent, 10), 100) / 100
    }

    /// 配置合法性修正
    public func sanitized() -> AppConfig {
        var c = self
        c.maxSupportedLEDs = min(max(c.maxSupportedLEDs, 1), 2048)
        c.ledCount = min(max(c.ledCount, 1), c.maxSupportedLEDs)
        c.ledsPerMeter = min(max(c.ledsPerMeter, 1), 200)
        c.fps = min(max(c.fps, 15), 60)
        c.psuRatedWatts = min(max(c.psuRatedWatts, 1), 5000)
        c.psuRatedAmps = min(max(c.psuRatedAmps, 0.1), 500)
        c.psuVoltage = min(max(c.psuVoltage, 3), 48)
        c.red.masterBrightness = min(max(c.red.masterBrightness, 0.05), 0.92)
        c.psuReservePercent = min(max(c.psuReservePercent, 10), 100)
        c.milliampsPerChannel = min(max(c.milliampsPerChannel, 1), 60)
        c.noiseFloorDB = min(max(c.noiseFloorDB, -90), -30)
        c.silenceThresholdDB = min(max(c.silenceThresholdDB, -70), -20)
        c.wledPort = max(c.wledPort, 1)
        c.red = c.red.sanitized()
        c.genre = c.genre.sanitized()
        return c
    }
}