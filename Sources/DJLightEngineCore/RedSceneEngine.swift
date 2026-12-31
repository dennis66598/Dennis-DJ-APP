import Foundation

// MARK: - RED PSYCHEDELIC 场景

/// 6 个音乐场景 + 2 个独立待机场景（BLOOD FLOW 同时是默认待机，见 `StandbyStyle`）。
public enum RedScene: String, CaseIterable, Codable, Sendable {
    case bloodFlow
    case redPulse
    case acidTrance
    case fireChaser
    case redDrop
    case inferno
    case darkAmbient
    case redBreathing

    /// 6 个主模式（右侧模式选择列）
    public static let modes: [RedScene] = [.bloodFlow, .redPulse, .acidTrance, .fireChaser, .redDrop, .inferno]

    /// 仅作为待机存在的两种场景（BLOOD FLOW 由 `StandbyStyle` 处理）
    public var isStandbyOnly: Bool { self == .darkAmbient || self == .redBreathing }

    public var code: String {
        switch self {
        case .bloodFlow: return "MODE 01"
        case .redPulse: return "MODE 02"
        case .acidTrance: return "MODE 03"
        case .fireChaser: return "MODE 04"
        case .redDrop: return "MODE 05"
        case .inferno: return "MODE 06"
        case .darkAmbient: return "STANDBY A"
        case .redBreathing: return "STANDBY B"
        }
    }

    public var title: String {
        switch self {
        case .bloodFlow: return "BLOOD FLOW"
        case .redPulse: return "RED PULSE"
        case .acidTrance: return "ACID TRANCE"
        case .fireChaser: return "FIRE CHASER"
        case .redDrop: return "RED DROP"
        case .inferno: return "INFERNO"
        case .darkAmbient: return "DARK AMBIENT"
        case .redBreathing: return "RED BREATHING"
        }
    }

    public var tagline: String {
        switch self {
        case .bloodFlow: return "血液流动 · 默认待机"
        case .redPulse: return "心跳脉冲 · House / Tech House"
        case .acidTrance: return "迷幻旋涡 · 迷幻段落"
        case .fireChaser: return "烈焰追逐 · 高能推进"
        case .redDrop: return "高潮爆发 · Drop"
        case .inferno: return "炼狱 · 持续高能"
        case .darkAmbient: return "暗域微光 · 待机"
        case .redBreathing: return "猩红呼吸 · 待机"
        }
    }

    public var detail: String {
        switch self {
        case .bloodFlow:
            return "像血液在暗红血管中流动，也像熔岩在黑暗里缓慢移动。深红底色，多道能量波沿灯带慢速推进，波后拖出渐暗尾迹；颜色只在深红、猩红与少量橙红之间过渡。"
        case .redPulse:
            return "每次 Kick 触发明亮的红色脉冲：中心像素先亮，再向两端扩散，随后平滑回落到深红。低频越强脉冲越明显，左右交替带出空间感。"
        case .acidTrance:
            return "多相位波形叠加 + 域扭曲 + 噪声调制，在深红、紫红、橙红之间连续流动。亮度呈非线性变化，像液态旋涡，不产生杂乱随机闪烁。"
        case .fireChaser:
            return "一个或多个炽红光点沿灯带高速移动，前端最亮，后方渐变尾迹，橙红只做火焰核心；速度跟随 Beat，数量随能量增加，支持正向 / 反向 / 双向。"
        case .redDrop:
            return "进入 Drop 时全灯带快速提亮，深红迅速切成高亮猩红，能量环从中心向两端扩散，短暂少量暖白强调，正反快速追逐；结束后回落 Groove。带冷却与滞回。"
        case .inferno:
            return "多层能量波叠加 + 连续双向追逐 + 高频余烬粒子，深红为核、紫红为深度、橙色为高温点缀。节奏增强时加速，音乐降低时自然收敛。"
        case .darkAmbient:
            return "极低亮度的深红微光，慢速呼吸与漂移，几乎不打扰环境。"
        case .redBreathing:
            return "整条灯带随 6 秒级周期缓慢呼吸，从深红浮到暗猩红再沉下去。"
        }
    }

    /// UI 强调色（十六进制）
    public var accentHex: UInt32 {
        switch self {
        case .bloodFlow: return 0x780014
        case .redPulse: return 0xC60025
        case .acidTrance: return 0x8E174E
        case .fireChaser: return 0xFF562B
        case .redDrop: return 0xFF1737
        case .inferno: return 0xFF562B
        case .darkAmbient: return 0x470009
        case .redBreathing: return 0xB30C25
        }
    }
}

/// 无音乐时的待机风格
public enum StandbyStyle: String, CaseIterable, Codable, Sendable {
    case bloodFlow
    case darkAmbient
    case redBreathing

    public var scene: RedScene {
        switch self {
        case .bloodFlow: return .bloodFlow
        case .darkAmbient: return .darkAmbient
        case .redBreathing: return .redBreathing
        }
    }

    public var displayName: String { scene.title }
    public var tagline: String { scene.tagline }
}

/// 自动 / 手动模式
public enum RedSelectionMode: String, CaseIterable, Codable, Sendable {
    case auto
    case manual

    public var displayName: String {
        switch self {
        case .auto: return "AUTO"
        case .manual: return "MANUAL"
        }
    }
}

/// 追逐方向
public enum ChaseDirection: String, CaseIterable, Codable, Sendable {
    case forward
    case reverse
    case both

    public var displayName: String {
        switch self {
        case .forward: return "正向 →"
        case .reverse: return "反向 ←"
        case .both: return "双向 ⇄"
        }
    }
}

// MARK: - 引擎参数

public struct RedEngineSettings: Codable, Equatable, Sendable {
    /// 总亮度上限（硬上限见 `maxMasterBrightness`）
    public var masterBrightness: Float = 0.85
    /// 整体能量
    public var energy: Float = 1.0
    /// 动态速度
    public var speed: Float = 1.0
    /// 音乐响应灵敏度
    public var sensitivity: Float = 1.0
    /// 颜色饱和度
    public var saturation: Float = 1.0
    /// 光迹长度
    public var tailLength: Float = 0.55
    /// 脉冲强度
    public var pulseStrength: Float = 1.0
    /// 场景切换平滑度（0 = 利落，1 = 很柔）
    public var transitionSmoothness: Float = 0.5

    // 待机
    public var standby: StandbyStyle = .bloodFlow
    /// 静音多久后进入待机（秒）
    public var standbySettleSeconds: Double = 3.5
    /// BLOOD FLOW 能量波数量 1...6
    public var waveCount: Int = 3

    // 追逐
    public var chaseDirection: ChaseDirection = .both

    // 模式
    public var mode: RedSelectionMode = .auto
    public var manualScene: RedScene = .redPulse

    // 统一调色板
    public var palette: RedPaletteSettings = RedPaletteSettings()

    /// 频闪保护（白热强调最小间隔 + Drop 冷却）
    public var strobeProtection: Bool = true

    public static let maxMasterBrightness: Float = 0.92
    public static let minTransitionSeconds: Double = 0.15
    public static let maxTransitionSeconds: Double = 1.8

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case masterBrightness, energy, speed, sensitivity, saturation, tailLength, pulseStrength, transitionSmoothness
        case standby, standbySettleSeconds, waveCount, chaseDirection, mode, manualScene, palette, strobeProtection
    }

    /// 兼容解码：字段缺失时按默认值补齐（便于后续版本增减参数）。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RedEngineSettings()
        masterBrightness = try c.decodeIfPresent(Float.self, forKey: .masterBrightness) ?? d.masterBrightness
        energy = try c.decodeIfPresent(Float.self, forKey: .energy) ?? d.energy
        speed = try c.decodeIfPresent(Float.self, forKey: .speed) ?? d.speed
        sensitivity = try c.decodeIfPresent(Float.self, forKey: .sensitivity) ?? d.sensitivity
        saturation = try c.decodeIfPresent(Float.self, forKey: .saturation) ?? d.saturation
        tailLength = try c.decodeIfPresent(Float.self, forKey: .tailLength) ?? d.tailLength
        pulseStrength = try c.decodeIfPresent(Float.self, forKey: .pulseStrength) ?? d.pulseStrength
        transitionSmoothness = try c.decodeIfPresent(Float.self, forKey: .transitionSmoothness) ?? d.transitionSmoothness
        standby = try c.decodeIfPresent(StandbyStyle.self, forKey: .standby) ?? d.standby
        standbySettleSeconds = try c.decodeIfPresent(Double.self, forKey: .standbySettleSeconds) ?? d.standbySettleSeconds
        waveCount = try c.decodeIfPresent(Int.self, forKey: .waveCount) ?? d.waveCount
        chaseDirection = try c.decodeIfPresent(ChaseDirection.self, forKey: .chaseDirection) ?? d.chaseDirection
        mode = try c.decodeIfPresent(RedSelectionMode.self, forKey: .mode) ?? d.mode
        manualScene = try c.decodeIfPresent(RedScene.self, forKey: .manualScene) ?? d.manualScene
        palette = (try? c.decodeIfPresent(RedPaletteSettings.self, forKey: .palette)) ?? d.palette
        strobeProtection = try c.decodeIfPresent(Bool.self, forKey: .strobeProtection) ?? d.strobeProtection
    }

    public func sanitized() -> RedEngineSettings {
        var s = self
        s.masterBrightness = min(max(s.masterBrightness, 0), RedEngineSettings.maxMasterBrightness)
        s.energy = min(max(s.energy, 0.25), 1.8)
        s.speed = min(max(s.speed, 0.2), 2.5)
        s.sensitivity = min(max(s.sensitivity, 0.4), 2.0)
        s.saturation = min(max(s.saturation, 0), 1.5)
        s.tailLength = min(max(s.tailLength, 0.05), 1.0)
        s.pulseStrength = min(max(s.pulseStrength, 0), 1.6)
        s.transitionSmoothness = min(max(s.transitionSmoothness, 0), 1.0)
        s.standbySettleSeconds = min(max(s.standbySettleSeconds, 1.5), 10)
        s.waveCount = min(max(s.waveCount, 1), 6)
        s.palette = s.palette.sanitized()
        return s
    }
}

// MARK: - RED PSYCHEDELIC 场景引擎

/// 与 `LightingSceneEngine` 同样的 `RenderInput → [RGB]` 契约，可直接替换接入 AppModel / DDP 链路。
/// 非线程安全：所有 `render` 调用必须在同一个串行队列上。
public final class RedSceneEngine {

    public private(set) var ledCount: Int
    public var settings: RedEngineSettings

    // 对外状态（UI / 测试读取）
    public private(set) var activeScene: RedScene = .bloodFlow
    public private(set) var isStandbyActive: Bool = true
    public private(set) var transitionCount: Int = 0
    public private(set) var dropTriggerCount: Int = 0
    public private(set) var strobeLimitedEvents: UInt64 = 0
    /// 实际放行的白热强调次数（受频闪保护限制）
    public private(set) var accentFireCount: Int = 0
    public private(set) var lastBlendDuration: Double = 0

    // 时间
    private var elapsed: Double = 0

    // 平滑特征
    private var bassS: Float = 0
    private var midS: Float = 0
    private var highS: Float = 0
    private var subS: Float = 0
    private var rmsS: Float = 0
    private var energyFast: Float = 0
    private var energySlow: Float = 0
    private var energySlope: Float = 0
    private var prevLowFlux: Float = 0
    private var transientNow: Float = 0

    // Kick / Beat
    private var lastBeatIndex: Int = -1
    private var lastKickTime: Double = -100
    private var kickEnv: Float = 0
    private var kickAmt: Float = 0
    private var kickAge: Float = 10
    private var kickPeriod: Float = 0

    // 场景状态机
    private var candidate: RedScene = .bloodFlow
    private var candidateTime: Double = 0
    private var activeSince: Double = 0
    private var silenceTime: Double = 0
    private var highEnergyTime: Double = 0
    private var lowEnergyTime: Double = 0
    private var infernoActive: Bool = false
    private var dropCooldownUntil: Double = -100
    private var dropBurst: Float = 0
    private var dropAge: Double = 0

    // 频闪保护
    private var lastAccentTime: Double = -100
    private var accentEnv: Float = 0

    // 帧间融合
    private var previousFrame: [RGB] = []
    private var blendFrom: [RGB] = []
    private var blendElapsed: Double = 0
    private var blendDuration: Double = 0

    public static let dropCooldownSeconds: Double = 6.0
    public static let accentMinInterval: Double = 0.30
    public static let infernoHoldSeconds: Double = 5.0
    public static let infernoEnterIntensity: Float = 0.86
    public static let infernoExitIntensity: Float = 0.60

    public init(ledCount: Int = 300, settings: RedEngineSettings = RedEngineSettings()) {
        self.ledCount = max(1, min(ledCount, 4096))
        self.settings = settings.sanitized()
    }

    // MARK: - 控制

    public func resize(ledCount: Int) {
        let n = max(1, min(ledCount, 4096))
        guard n != self.ledCount else { return }
        self.ledCount = n
        previousFrame = []
        blendFrom = []
        blendDuration = 0
        blendElapsed = 0
    }

    /// 重置全部运行态（Rekordbox 退出 / 重新连接时调用）。
    public func reset() {
        elapsed = 0
        bassS = 0; midS = 0; highS = 0; subS = 0; rmsS = 0
        energyFast = 0; energySlow = 0; energySlope = 0
        prevLowFlux = 0; transientNow = 0
        lastBeatIndex = -1
        lastKickTime = -100
        kickEnv = 0; kickAmt = 0; kickAge = 10; kickPeriod = 0
        activeScene = .bloodFlow
        isStandbyActive = true
        candidate = .bloodFlow
        candidateTime = 0
        activeSince = 0
        silenceTime = 0
        highEnergyTime = 0
        lowEnergyTime = 0
        infernoActive = false
        dropCooldownUntil = -100
        dropBurst = 0
        dropAge = 0
        lastAccentTime = -100
        accentEnv = 0
        previousFrame = []
        blendFrom = []
        blendElapsed = 0
        blendDuration = 0
        lastBlendDuration = 0
    }

    // MARK: - 主渲染

    public func render(_ input: RenderInput) -> [RGB] {
        let dt = Float(min(max(input.dt, 0.001), 0.1))
        elapsed += Double(dt)

        let st = settings.sanitized()
        updateSignals(input, dt: dt, st: st)
        updateTimers(input, dt: dt, st: st)
        updateScene(input, dt: dt, st: st)

        let stops = RedPalette.stops(st.palette)
        let raw: [RGB]
        switch activeScene {
        case .bloodFlow: raw = renderBloodFlow(input, st, stops)
        case .redPulse: raw = renderRedPulse(input, st, stops)
        case .acidTrance: raw = renderAcidTrance(input, st, stops)
        case .fireChaser: raw = renderFireChaser(input, st, stops)
        case .redDrop: raw = renderRedDrop(input, st, stops)
        case .inferno: raw = renderInferno(input, st, stops)
        case .darkAmbient: raw = renderDarkAmbient(input, st, stops)
        case .redBreathing: raw = renderRedBreathing(input, st, stops)
        }

        // 场景交叉融合
        var frame: [RGB]
        if blendDuration > 0 && blendFrom.count == raw.count {
            blendElapsed += Double(dt)
            let k = Float(min(max(blendElapsed / blendDuration, 0), 1))
            let s = k * k * (3 - 2 * k)
            frame = [RGB](repeating: .black, count: raw.count)
            for i in 0..<raw.count {
                frame[i] = RGB.lerp(blendFrom[i], raw[i], s)
            }
            if k >= 1 {
                blendDuration = 0
                blendFrom = []
            }
        } else {
            frame = raw
        }

        // 总亮度 + 软压缩（亮度上限）
        let master = min(max(st.masterBrightness, 0), RedEngineSettings.maxMasterBrightness)
        for i in 0..<frame.count {
            frame[i] = RGB(
                r: softClip(frame[i].r * master),
                g: softClip(frame[i].g * master),
                b: softClip(frame[i].b * master)
            )
        }

        previousFrame = frame
        return frame
    }

    // MARK: - 特征平滑

    private func updateSignals(_ input: RenderInput, dt: Float, st: RedEngineSettings) {
        let f = input.features
        let sens = st.sensitivity
        let aFast = 1 - expf(-dt / 0.055)
        bassS += aFast * (f.bass - bassS)
        midS += aFast * (f.mid - midS)
        highS += aFast * (f.high - highS)
        subS += aFast * (f.sub - subS)
        rmsS += aFast * (f.rms - rmsS)

        // 归一化能量：-45 dB → 0，-12 dB → 1
        let eRaw = min(max((f.rmsDB + 45) / 33, 0), 1) * sens
        let e = min(max(eRaw, 0), 1.15)
        energyFast += (1 - expf(-dt / 0.08)) * (e - energyFast)
        energySlow += (1 - expf(-dt / 2.2)) * (e - energySlow)
        energySlope = energyFast - energySlow

        // Kick：优先 BeatTracker 拍点；未锁定时退回低频通量瞬态
        let beat = input.beat
        let lockedBeat = beat.locked && beat.bpm > 1
        var kickHit = false
        if lockedBeat && beat.beatCount != lastBeatIndex {
            lastBeatIndex = beat.beatCount
            kickHit = true
        }
        let lowThreshold = min(max(0.60 / max(sens, 0.3), 0.25), 0.92)
        let lowOnset = f.lowFlux > lowThreshold && f.lowFlux > prevLowFlux + 0.05
        prevLowFlux = f.lowFlux

        kickEnv *= expf(-dt / 0.15)
        if kickHit {
            kickEnv = 1
            lastKickTime = elapsed
        } else if !lockedBeat && lowOnset {
            kickEnv = max(kickEnv, 0.72)
            lastKickTime = elapsed
        }
        let phaseKick: Float = lockedBeat ? Float(exp(-beat.phase * 4.4)) : 0
        kickAmt = min(max(max(kickEnv, phaseKick), 0), 1)
        if lockedBeat {
            kickAge = Float(beat.phase) * Float(60.0 / beat.bpm)
            kickPeriod = Float(60.0 / beat.bpm)
        } else {
            kickAge = Float(max(0, elapsed - lastKickTime))
            kickPeriod = 0
        }
        transientNow = f.transient
    }

    // MARK: - 定时器 / 滞回

    private func updateTimers(_ input: RenderInput, dt: Float, st: RedEngineSettings) {
        let sec = input.section.section
        let inten = input.section.intensity

        // Inferno 滞回：持续高能 5s 才进入，跌到 0.60 以下 2.5s 才退出
        if sec == .groove || sec == .buildUp {
            if inten >= RedSceneEngine.infernoEnterIntensity && input.beat.locked {
                highEnergyTime += Double(dt)
            } else {
                highEnergyTime = max(0, highEnergyTime - Double(dt) * 0.5)
            }
            if inten < RedSceneEngine.infernoExitIntensity {
                lowEnergyTime += Double(dt)
            } else {
                lowEnergyTime = 0
            }
        } else {
            highEnergyTime = max(0, highEnergyTime - Double(dt))
            lowEnergyTime = 0
        }
        if !infernoActive && highEnergyTime >= RedSceneEngine.infernoHoldSeconds {
            infernoActive = true
        }
        if infernoActive && (lowEnergyTime >= 2.5 || sec == .breakSection || sec == .idle) {
            infernoActive = false
            highEnergyTime = 0
        }

        // Drop 计时
        if activeScene == .redDrop { dropAge += Double(dt) }
        dropBurst *= expf(-dt / 0.80)
        if dropBurst < 0.001 { dropBurst = 0 }
        accentEnv *= expf(-dt / 0.16)
        if accentEnv < 0.002 { accentEnv = 0 }

        // 静音计时（带衰减，短暂停顿不进入待机）
        if input.features.isSilent {
            silenceTime += Double(dt)
        } else {
            silenceTime = 0
        }
    }

    // MARK: - 场景映射

    private func computeDesired(_ input: RenderInput, st: RedEngineSettings) -> (scene: RedScene, standby: Bool) {
        if st.mode == .manual {
            let s = st.manualScene
            return (s, s.isStandbyOnly)
        }
        if silenceTime >= st.standbySettleSeconds {
            return (st.standby.scene, true)
        }
        let sec = input.section.section
        let inten = input.section.intensity

        if sec == .drop && elapsed >= dropCooldownUntil {
            return (.redDrop, false)
        }
        if sec == .breakSection {
            return (inten < 0.22 ? .bloodFlow : .acidTrance, false)
        }
        if sec == .buildUp {
            return (.fireChaser, false)
        }
        if sec == .transition {
            if !activeScene.isStandbyOnly && !isStandbyActive {
                return (activeScene, false)
            }
            return (.acidTrance, false)
        }
        if sec == .idle {
            // 短暂静音：保持当前场景（若是待机则继续待机），静音满 settle 才切待机
            if isStandbyActive { return (st.standby.scene, true) }
            return (activeScene, false)
        }
        if sec == .ambient {
            return (.acidTrance, false)
        }
        // groove 及兜底
        if infernoActive {
            return (.inferno, false)
        }
        if energySlope > 0.085 && inten > 0.38 {
            return (.fireChaser, false)
        }
        return (.redPulse, false)
    }

    private func updateScene(_ input: RenderInput, dt: Float, st: RedEngineSettings) {
        let desired = computeDesired(input, st: st)

        if st.mode == .manual {
            if desired.scene != activeScene {
                switchTo(desired.scene, standby: desired.standby, st: st)
            } else {
                isStandbyActive = desired.standby
            }
            return
        }

        if desired.scene == activeScene {
            candidate = desired.scene
            candidateTime = 0
            isStandbyActive = desired.standby
            return
        }

        if candidate != desired.scene {
            candidate = desired.scene
            candidateTime = 0
        }
        candidateTime += Double(dt)
        let dwell = elapsed - activeSince
        let instant = desired.scene == .redDrop
            || (activeScene == .redDrop && dwell >= 1.0)
            || activeScene.isStandbyOnly
            || desired.standby
        if instant || (candidateTime >= 0.35 && dwell >= 1.0) {
            switchTo(desired.scene, standby: desired.standby, st: st)
        }
    }

    private func switchTo(_ target: RedScene, standby: Bool, st: RedEngineSettings) {
        let prev = activeScene
        if prev == .redDrop && target != .redDrop {
            dropCooldownUntil = elapsed + RedSceneEngine.dropCooldownSeconds
            dropBurst *= 0.35
        }
        if target == .inferno { infernoActive = true }
        if prev == .inferno && target != .inferno { infernoActive = false }

        if previousFrame.count == ledCount {
            blendFrom = previousFrame
            blendElapsed = 0
        } else {
            blendFrom = []
        }
        let sm = Double(min(max(st.transitionSmoothness, 0), 1))
        var dur = RedEngineSettings.minTransitionSeconds
            + (RedEngineSettings.maxTransitionSeconds - RedEngineSettings.minTransitionSeconds) * sm * sm
        if target == .redDrop { dur = min(dur, 0.10 + 0.20 * sm) }
        if target.isStandbyOnly { dur = min(dur, 0.40 + 0.90 * sm) }
        blendDuration = max(dur, 0.05)
        lastBlendDuration = blendDuration

        activeScene = target
        activeSince = elapsed
        transitionCount += 1
        isStandbyActive = standby

        if target == .redDrop {
            dropBurst = 1
            dropAge = 0
            dropTriggerCount += 1
            // 白热强调受频闪保护：两次之间的最小间隔
            if !st.strobeProtection || (elapsed - lastAccentTime) >= RedSceneEngine.accentMinInterval {
                lastAccentTime = elapsed
                accentEnv = 1
                accentFireCount += 1
            } else {
                strobeLimitedEvents += 1
            }
        }
    }

    // MARK: - 小工具

    @inline(__always) private func frac(_ x: Float) -> Float { x - floor(x) }

    @inline(__always) private func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }

    @inline(__always) private func smoothStep(_ x: Float) -> Float {
        let t = clamp01(x)
        return t * t * (3 - 2 * t)
    }

    @inline(__always) private func softClip(_ v: Float) -> Float {
        if v <= 0.86 { return max(v, 0) }
        return 0.86 + 0.14 * tanhf((v - 0.86) / 0.14)
    }

    /// 确定性伪随机（-1..1）
    @inline(__always) private func hash1(_ i: Float) -> Float {
        let n = sinf(i * 127.1 + 311.7) * 43758.5453
        return (n - floor(n)) * 2 - 1
    }

    /// 平滑一维值噪声（-1..1）
    private func noise1(_ x: Float) -> Float {
        let i = floorf(x)
        let f = x - i
        let a = hash1(i)
        let b = hash1(i + 1)
        let u = f * f * (3 - 2 * f)
        return a + (b - a) * u
    }

    /// 追光波头剖面：`head` 为波头位置（0..1），`pixel` 为像素位置。
    /// 波头处最亮；后方 `tailLen` 内二次衰减；前方 `front` 内平滑抬起（避免波头越过像素时跳变）。
    @inline(__always) private func waveProfile(head: Float, pixel: Float, tailLen: Float, front: Float = 0.04) -> Float {
        let d = frac(head - pixel)
        let sd: Float = d > 0.5 ? d - 1 : d // >0 在波头后方，<0 在波头前方
        if sd >= 0 {
            if sd >= tailLen { return 0 }
            let q = sd / tailLen
            return (1 - q) * (1 - q) * (1 - 0.35 * q)
        } else {
            if -sd >= front { return 0 }
            let t = (sd + front) / front
            return t * t * (3 - 2 * t)
        }
    }

    /// 归一化到满值 V=1：调色板颜色提供色相/饱和度，亮度完全由场景的 v 控制。
    @inline(__always) private func normalizedChroma(_ c: RGB) -> RGB {
        let m = max(c.r, max(c.g, c.b))
        if m <= 1e-4 { return .black }
        let k = 1 / m
        return RGB(r: c.r * k, g: c.g * k, b: c.b * k)
    }

    @inline(__always) private func tint(_ raw: Float, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> RGB {
        let sat = st.saturation * st.palette.saturation
        let p = RedPalette.mapPosition(raw, direction: st.palette.direction)
        return normalizedChroma(RedPalette.color(at: p, stops: stops, saturation: sat))
    }

    @inline(__always) private func accent(_ preset: RedPalettePreset, _ st: RedEngineSettings) -> RGB {
        normalizedChroma(RedPalette.flat(preset, saturation: st.saturation * st.palette.saturation))
    }

    // MARK: - MODE 01 · BLOOD FLOW

    private func renderBloodFlow(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let waves = max(1, min(st.waveCount, 6))
        let spd = st.speed
        let tailLen = 0.20 + 0.50 * st.tailLength
        let breath = 0.5 + 0.5 * sinf(2 * .pi * t / 10.5 + 0.6)
        let gain = (0.65 + 0.35 * energySlow) * st.energy
        let tailGain = 0.42 + 0.30 * st.tailLength
        let dir = st.palette.direction

        var heads = [Float](repeating: 0, count: waves)
        var amps = [Float](repeating: 0, count: waves)
        for k in 0..<waves {
            let fk = Float(k)
            // 每条波速度略有差异且随时间缓慢漂移，避免机械循环
            let v = 0.055 * spd * (0.72 + 0.20 * sinf(fk * 1.9 + 0.7)) * (1 + 0.18 * sinf(2 * .pi * t / (19 + 4.5 * fk) + fk))
            let offset = frac(fk * 0.37 + 0.11)
            heads[k] = frac(offset + t * v)
            amps[k] = 0.72 + 0.28 * sinf(2 * .pi * t / (7.3 + 2.1 * fk) + fk * 2.1)
        }

        for i in 0..<n {
            let x = Float(i) * inv
            var field: Float = 0
            for k in 0..<waves {
                let h = heads[k]
                var w: Float
                switch dir {
                case .forward: w = waveProfile(head: h, pixel: x, tailLen: tailLen)
                case .reverse: w = waveProfile(head: 1 - h, pixel: 1 - x, tailLen: tailLen)
                case .mirrored: w = max(waveProfile(head: h, pixel: x, tailLen: tailLen),
                                        waveProfile(head: 1 - h, pixel: 1 - x, tailLen: tailLen))
                }
                if w > 0 {
                    field += w * amps[k]
                }
            }
            let body = (0.06 + 0.055 * breath) * st.energy
            let wob = 0.02 * sinf(2 * .pi * (x * 1.6 + t * 0.011))
            var v = body * (0.85 + 0.30 * (1 - x)) + wob
            v += field * tailGain * gain * (0.55 + 0.45 * st.pulseStrength) * 0.85
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            let raw = 0.12 + 0.26 * field
            out[i] = tint(raw, st, stops).scaled(v)
        }
        return out
    }

    // MARK: - MODE 02 · RED PULSE

    private func renderRedPulse(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let beat = input.beat
        let locked = beat.locked && beat.bpm > 1
        let period = max(kickPeriod, 0.15)
        let sinceBeat = kickAge
        // 扩散环：每个拍点从中心向两端推一次
        let ringR = min(sinceBeat / period * 1.45, 1.7)
        let ringAmp = locked ? expf(-sinceBeat * 3.2) : expf(-sinceBeat * 4.0)
        let alt: Float = (beat.beatCount % 2 == 0) ? 1 : -1
        let gain = (0.55 + 0.45 * bassS) * (0.55 + 0.45 * st.pulseStrength) * (0.72 + 0.28 * energySlow)
        let breath = 0.5 + 0.5 * sinf(2 * .pi * t / 8.5)

        for i in 0..<n {
            let x = Float(i) * inv
            let d = abs(x - 0.5) * 2 // 0 中心 → 1 两端
            let dw = d - ringR
            let ring = expf(-(dw * dw) / 0.018) * ringAmp
            let centre = expf(-(d * d) / 0.10) * kickAmt
            // 左右交替轻微偏向
            let side: Float = (x < 0.5 ? -alt : alt) * 0.10 * kickAmt * (0.25 + 0.75 * d)
            var v = (0.055 + 0.035 * breath) * st.energy
            v += (0.55 * kickAmt + 0.38 * ring + 0.20 * centre) * gain
            v += side * gain
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            let heat = clamp01(0.12 + 0.42 * kickAmt * (0.4 + 0.6 * bassS) + 0.22 * ring + 0.05 * sinf(2 * .pi * t / 13))
            out[i] = tint(heat + 0.05 * x, st, stops).scaled(v)
        }
        return out
    }

    // MARK: - MODE 03 · ACID TRANCE

    private func renderAcidTrance(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let spd = st.speed
        let phase = t * 0.30 * spd
        let energy = 0.55 + 0.45 * energySlow
        let gain = 0.75 + 0.35 * min(max(st.energy, 0.3), 1.6)
        let purpleK = st.palette.weightFactor(for: .darkMagenta)
        let purple = accent(.darkMagenta, st)
        let hotK = st.palette.weightFactor(for: .hotRed)

        for i in 0..<n {
            let x = Float(i) * inv
            // 多层相位扭曲 + 噪声调制（旋涡 / 液态）
            let w1 = sinf(2 * .pi * (x * 2.1 - phase * 1.25) + 0.9 * sinf(2 * .pi * (x * 0.9 + phase * 0.45)))
            let w2 = sinf(2 * .pi * (x * 4.3 + phase * 2.1) + 1.3 * w1 * 0.45 + 0.8 * sinf(2 * .pi * (x * 1.3 - phase * 0.7)))
            let w3 = noise1(x * 3.1 + t * 0.35 * spd)
            let swirl = clamp01(0.5 + 0.30 * w1 + 0.20 * w2 + 0.12 * w3)
            // 非线性亮度
            let shaped = powf(swirl, 1.7)
            var v = (0.14 + 0.52 * shaped) * energy * gain
            v += 0.20 * kickAmt * st.pulseStrength * (0.35 + 0.65 * swirl)
            v += 0.05 * w3
            v *= (0.88 + 0.22 * midS)
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            // 主色：深红 → 猩红 → 炽红 → 熔岩橙
            let pos = 0.06 + 0.55 * swirl + 0.10 * (0.5 + 0.5 * sinf(2 * .pi * (phase * 0.27 + x * 0.75)))
            var c = tint(pos, st, stops)
            // 低 swirl 区偏紫红，形成深度
            let pm = clamp01((0.42 - swirl) / 0.42) * 0.50 * purpleK
            c = RGB.lerp(c, purple, pm)
            // 一条细的“酸线”高亮
            let acid = expf(-powf((frac(x * 1.7 - t * 0.42 * spd) - 0.5) / 0.16, 2))
            c = RGB.lerp(c, accent(.hotRed, st), acid * 0.35 * hotK)
            out[i] = c.scaled(v)
        }
        return out
    }

    // MARK: - MODE 04 · FIRE CHASER

    private func renderFireChaser(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let beat = input.beat
        let bpmScale: Float = (beat.locked && beat.bpm > 1) ? min(max(Float(beat.bpm) / 128, 0.70), 1.45) : 1.0
        let energyFactor = clamp01(0.22 + 0.55 * energySlow + 0.35 * bassS)
        let count = max(1, min(5, Int(1 + energyFactor * 2.2)))
        let speed = 0.32 * st.speed * bpmScale * (0.85 + 0.25 * kickAmt)
        let tailLen = 0.08 + 0.34 * st.tailLength
        let gain = (0.55 + 0.45 * st.pulseStrength) * (0.70 + 0.30 * energySlow) * st.energy
        let orangeK = st.palette.weightFactor(for: .lavaOrange)
        let whiteK = st.palette.weightFactor(for: .warmWhite)
        let orange = accent(.lavaOrange, st)
        let warmWhite = accent(.warmWhite, st)

        var dirs = [Float](repeating: 1, count: count)
        var pos = [Float](repeating: 0, count: count)
        for k in 0..<count {
            let fk = Float(k)
            let dir: Float
            switch st.chaseDirection {
            case .forward: dir = 1
            case .reverse: dir = -1
            case .both: dir = (k % 2 == 0) ? 1 : -1
            }
            let offset = frac(fk * 0.31 + 0.07)
            pos[k] = frac(offset + dir * t * speed * (1.0 + 0.04 * fk))
            dirs[k] = dir
        }

        for i in 0..<n {
            let x = Float(i) * inv
            var heat: Float = 0
            for k in 0..<count {
                let w = dirs[k] > 0
                    ? waveProfile(head: pos[k], pixel: x, tailLen: tailLen, front: 0.03)
                    : waveProfile(head: 1 - pos[k], pixel: 1 - x, tailLen: tailLen, front: 0.03)
                if w > heat { heat = w }
            }
            var v = (0.03 + 0.03 * (0.5 + 0.5 * sinf(2 * .pi * t / 9))) * st.energy
            v += heat * 0.92 * gain
            // 高频余烬粒子
            if highS > 0.18 && heat > 0.02 {
                let g = noise1(x * 41 + floorf(t * 14) * 3.17)
                if g > 0.55 { v += (g - 0.55) * 0.55 * highS * heat }
            }
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            var c = tint(0.14 + 0.50 * heat, st, stops)
            c = RGB.lerp(c, orange, smoothStep((heat - 0.70) / 0.30) * 0.45 * min(max(orangeK, 0), 1.5))
            c = RGB.lerp(c, warmWhite, smoothStep((heat - 0.93) / 0.07) * 0.32 * min(whiteK, 1))
            out[i] = c.scaled(v)
        }
        return out
    }

    // MARK: - MODE 05 · RED DROP

    private func renderRedDrop(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let spd = st.speed
        let burst = dropBurst
        let age = Float(dropAge)
        let tailLen = 0.10 + 0.14 * st.tailLength
        let chaseSpeed = 0.85 + 0.35 * spd
        let pf = frac(t * chaseSpeed)
        let pr = frac(-t * chaseSpeed * 0.83 + 0.37)
        let ringPhase = frac(age * (0.85 + 0.45 * spd))
        let gain = (0.55 + 0.45 * st.pulseStrength) * (0.75 + 0.25 * energySlow) * st.energy
        let warmWhite = accent(.warmWhite, st)

        for i in 0..<n {
            let x = Float(i) * inv
            let d = abs(x - 0.5) * 2
            // 中心向两端的能量扩散环
            let dw = d - ringPhase * 1.2
            let ring = expf(-(dw * dw) / 0.012) * (0.35 + 0.65 * burst)
            // 正反快速追逐
            var chase = waveProfile(head: pf, pixel: x, tailLen: tailLen, front: 0.035)
            chase = max(chase, waveProfile(head: 1 - pr, pixel: 1 - x, tailLen: tailLen, front: 0.035))
            let base = 0.10 + 0.34 * burst
            var v = base * (0.7 + 0.3 * st.energy)
            v += 0.45 * ring * gain + 0.30 * chase * gain
            v += 0.28 * kickAmt * st.pulseStrength * gain
            v += 0.18 * burst * burst
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            let raw = 0.12 + 0.50 * burst + 0.10 * ring + 0.12 * chase
            var c = tint(raw, st, stops)
            let wmix = accentEnv * 0.42 * smoothStep(chase * 0.7 + ring * 0.8 + 0.15 * burst)
            c = RGB.lerp(c, warmWhite, wmix)
            out[i] = c.scaled(v)
        }
        return out
    }

    // MARK: - MODE 06 · INFERNO

    private func renderInferno(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let spd = st.speed
        let ef = min(max(energyFast, 0), 1.15)
        let gain = (0.72 + 0.30 * energySlow) * st.energy
        let waveSpeed = (0.085 + 0.085 * ef) * spd
        let chaseSpeed = (0.55 + 0.45 * ef) * spd
        let pA = frac(t * chaseSpeed)
        let pB = frac(-t * chaseSpeed * 0.9 + 0.41)
        let tailLen = 0.09 + 0.12 * st.tailLength
        let purpleK = st.palette.weightFactor(for: .darkMagenta)
        let orangeK = st.palette.weightFactor(for: .lavaOrange)
        let whiteK = st.palette.weightFactor(for: .warmWhite)
        let purple = accent(.darkMagenta, st)
        let orange = accent(.lavaOrange, st)
        let warmWhite = accent(.warmWhite, st)

        for i in 0..<n {
            let x = Float(i) * inv
            let w1 = 0.5 + 0.5 * sinf(2 * .pi * (x * 1.6 - t * waveSpeed * 1.1) + 0.7 * sinf(2 * .pi * (x * 0.7 + t * waveSpeed * 0.45)))
            let w2 = 0.5 + 0.5 * sinf(2 * .pi * (x * 3.3 + t * waveSpeed * 1.9) + 1.1 * w1)
            let w3 = 0.5 + 0.5 * sinf(2 * .pi * (x * 5.9 - t * waveSpeed * 2.7) + 2.0 * w2)
            let wave = clamp01(0.45 * w1 + 0.33 * w2 + 0.22 * w3)
            var chase = waveProfile(head: pA, pixel: x, tailLen: tailLen, front: 0.03)
            chase = max(chase, waveProfile(head: 1 - pB, pixel: 1 - x, tailLen: tailLen, front: 0.03))
            var spark: Float = 0
            if highS > 0.2 {
                let g = noise1(x * 53 + floorf(t * 16) * 5.71)
                let mask = smoothStep((wave - 0.45) / 0.5)
                if g > 0.62 { spark = (g - 0.62) * 0.9 * highS * mask }
            }
            var v = 0.08 + 0.28 * wave * gain
            v += 0.36 * chase * (0.6 + 0.4 * kickAmt) * gain
            v += 0.30 * kickAmt * st.pulseStrength * (0.35 + 0.65 * wave) * gain
            v += spark * 0.5
            v *= (0.75 + 0.25 * min(ef, 1))
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            var c = tint(0.08 + 0.50 * wave + 0.14 * chase, st, stops)
            let depth = clamp01((1 - wave) * 0.38 * purpleK * (0.6 + 0.4 * (1 - ef)))
            c = RGB.lerp(c, purple, depth)
            c = RGB.lerp(c, orange, smoothStep((chase - 0.55) / 0.45) * 0.40 * min(orangeK, 1.5))
            c = RGB.lerp(c, warmWhite, smoothStep((chase - 0.90) / 0.10) * 0.22 * min(whiteK, 1))
            out[i] = c.scaled(v)
        }
        return out
    }

    // MARK: - STANDBY · DARK AMBIENT

    private func renderDarkAmbient(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let slow = 0.5 + 0.5 * sinf(2 * .pi * t / 19.0 + 0.3)
        let purpleK = st.palette.weightFactor(for: .darkMagenta)
        let purple = accent(.darkMagenta, st)

        for i in 0..<n {
            let x = Float(i) * inv
            let drift = 0.5 + 0.5 * sinf(2 * .pi * (x * 0.9 + t * 0.008))
            var v = 0.022 + 0.030 * slow * (0.45 + 0.55 * drift)
            v *= st.energy
            if v > 1 { v = 1 }
            let raw = 0.13 + 0.06 * drift + 0.04 * slow
            var c = tint(raw, st, stops)
            c = RGB.lerp(c, purple, (1 - drift) * 0.22 * min(purpleK, 1.5))
            out[i] = c.scaled(v)
        }
        return out
    }

    // MARK: - STANDBY · RED BREATHING

    private func renderRedBreathing(_ input: RenderInput, _ st: RedEngineSettings, _ stops: [PaletteStop]) -> [RGB] {
        let n = ledCount
        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = Float(elapsed)
        let period = 6.4 / max(st.speed, 0.3)
        let ph = 0.5 - 0.5 * cosf(2 * .pi * t / period)
        let breath = ph * ph * (3 - 2 * ph)

        for i in 0..<n {
            let x = Float(i) * inv
            let edge = 0.85 + 0.15 * sinf(.pi * x)
            var v = (0.035 + 0.24 * breath) * edge * st.energy
            if v < 0 { v = 0 }
            if v > 1 { v = 1 }
            let raw = 0.14 + 0.10 * breath + 0.05 * (1 - x)
            out[i] = tint(raw, st, stops).scaled(v)
        }
        return out
    }
}