import Foundation

// MARK: - 渲染上下文（纯函数输入）

/// 一帧渲染需要的全部信号与状态快照。`GenreFieldRenderer` 只读它，不持有状态，便于单测与预览复用。
public struct GenreRenderContext: Sendable {
    public var time: Float
    public var profile: GenreProfile
    public var shared: RedEngineSettings
    public var state: GenreState
    public var buildAmount: Float
    public var breakAmount: Float
    /// 已按当前 Profile 衰减的 Kick 包络（1 = 刚击中 → 0）
    public var kickEnv: Float
    public var kickAge: Float
    /// 错位脉冲的左右包络（beatIndex 奇偶交替触发）
    public var sideAEnv: Float
    public var sideBEnv: Float
    public var energyFast: Float
    public var energySlow: Float
    public var bass: Float
    public var mid: Float
    public var high: Float
    public var lowFlux: Float
    public var transientEnv: Float
    /// 小节奇偶（用于左右交替流动）：+1 / -1
    public var barAlternate: Float
    public var dropAge: Float
    /// 本次 DROP 是否允许短暂亮色强调（频闪保护 / Profile 设置决定）
    public var flashAllowed: Bool
    /// 自定义 beatSensitivity 倍率
    public var sensitivityScale: Float

    public init(
        time: Float, profile: GenreProfile, shared: RedEngineSettings, state: GenreState,
        buildAmount: Float = 0, breakAmount: Float = 0, kickEnv: Float = 0, kickAge: Float = 10,
        sideAEnv: Float = 0, sideBEnv: Float = 0, energyFast: Float = 0, energySlow: Float = 0,
        bass: Float = 0, mid: Float = 0, high: Float = 0, lowFlux: Float = 0, transientEnv: Float = 0,
        barAlternate: Float = 1, dropAge: Float = 0, flashAllowed: Bool = false, sensitivityScale: Float = 1
    ) {
        self.time = time
        self.profile = profile
        self.shared = shared
        self.state = state
        self.buildAmount = buildAmount
        self.breakAmount = breakAmount
        self.kickEnv = kickEnv
        self.kickAge = kickAge
        self.sideAEnv = sideAEnv
        self.sideBEnv = sideBEnv
        self.energyFast = energyFast
        self.energySlow = energySlow
        self.bass = bass
        self.mid = mid
        self.high = high
        self.lowFlux = lowFlux
        self.transientEnv = transientEnv
        self.barAlternate = barAlternate
        self.dropAge = dropAge
        self.flashAllowed = flashAllowed
        self.sensitivityScale = sensitivityScale
    }
}

// MARK: - 统一像素渲染器

/// 一个灯光渲染引擎：所有风格共用这里的公式，Profile 只提供参数（调色板 + 运动 + 状态表达）。
public enum GenreFieldRenderer {

    // MARK: 小工具

    @inline(__always) static func frac(_ x: Float) -> Float { x - floor(x) }
    @inline(__always) static func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
    @inline(__always) static func smoothStep(_ x: Float) -> Float {
        let t = clamp01(x)
        return t * t * (3 - 2 * t)
    }
    @inline(__always) static func softClip(_ v: Float) -> Float {
        if v <= 0.86 { return max(v, 0) }
        return 0.86 + 0.14 * tanhf((v - 0.86) / 0.14)
    }
    @inline(__always) static func hash1(_ i: Float) -> Float {
        let n = sinf(i * 127.1 + 311.7) * 43758.5453
        return (n - floor(n)) * 2 - 1
    }
    static func noise1(_ x: Float) -> Float {
        let i = floorf(x)
        let f = x - i
        let a = hash1(i)
        let b = hash1(i + 1)
        let u = f * f * (3 - 2 * f)
        return a + (b - a) * u
    }

    /// 光点/波头剖面：`head` 波头位置，`pixel` 像素位置，后方 `tailLen` 二次衰减，前方 `front` 平滑抬起。
    @inline(__always) static func waveProfile(head: Float, pixel: Float, tailLen: Float, front: Float = 0.04) -> Float {
        let d = frac(head - pixel)
        let sd: Float = d > 0.5 ? d - 1 : d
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

    // MARK: DROP / IMPACT 包络

    struct ImpactShape {
        var boost: Float = 0      // 整条亮度抬升
        var accent: Float = 0     // 强调色混合
        var flash: Float = 0      // 短暂的亮色强调（受频闪保护）
        var chase: Float = 0      // 追加追逐幅度
        var flowAdd: Float = 0    // 追加流动幅度
        var colorShift: Float = 0 // 颜色环位置偏移
    }

    static func env(_ age: Float, attack: Float, hold: Float, fall: Float) -> Float {
        let a = smoothStep(min(age / max(attack, 0.01), 1))
        let fallStart = attack + hold
        let f: Float = age <= fallStart ? 1 : 1 - smoothStep((age - fallStart) / max(fall, 0.05))
        return a * max(f, 0)
    }

    static func impactShape(_ style: ImpactStyle, age: Float, duration: Float, flashAllowed: Bool) -> ImpactShape {
        let d = max(duration, 0.6)
        var s = ImpactShape()
        switch style {
        case .crimsonBurst:
            let e = env(age, attack: 0.06, hold: d * 0.25, fall: d * 0.75)
            let flash = flashAllowed ? expf(-age * 14) : 0
            s.boost = e * 0.58
            s.accent = e * 0.42 + flash * 0.50
            s.flash = flash
            s.chase = e * 0.55
            s.flowAdd = e * 0.40
            s.colorShift = e * 0.06
        case .coralGoldLift:
            let e = env(age, attack: 0.22, hold: d * 0.38, fall: d * 0.62)
            s.boost = e * 0.30
            s.accent = e * 0.58
            s.chase = e * 0.45
            s.flowAdd = e * 0.25
            s.colorShift = e * 0.16
        case .amberPunch:
            let e = env(age, attack: 0.035, hold: d * 0.18, fall: d * 0.82)
            let flash = flashAllowed ? expf(-age * 10) : 0
            s.boost = e * 0.42
            s.accent = e * 0.30 + flash * 0.45
            s.flash = flash * 0.8
            s.chase = e * 0.20
            s.flowAdd = 0
            s.colorShift = e * 0.05
        case .goldenRoll:
            let e = env(age, attack: 0.28, hold: d * 0.45, fall: d * 0.55)
            s.boost = e * 0.30
            s.accent = e * 0.60
            s.chase = e * 0.22
            s.flowAdd = e * 0.55
            s.colorShift = e * 0.22
        case .goldLift:
            let e = env(age, attack: 0.65, hold: d * 0.42, fall: d * 0.58)
            s.boost = e * 0.25
            s.accent = e * 0.62
            s.chase = e * 0.08
            s.flowAdd = e * 0.18
            s.colorShift = e * 0.30
        case .roseBloom:
            let e = env(age, attack: 0.75, hold: d * 0.40, fall: d * 0.60)
            s.boost = e * 0.20
            s.accent = e * 0.30
            s.chase = 0
            s.flowAdd = e * 0.10
            s.colorShift = e * 0.12
        case .violetBurst:
            let e = env(age, attack: 0.07, hold: d * 0.32, fall: d * 0.68)
            let flash = flashAllowed ? expf(-age * 16) : 0
            s.boost = e * 0.18
            s.accent = e * 0.50 + flash * 0.55
            s.flash = flash
            s.chase = e * 0.65
            s.flowAdd = e * 0.40
            s.colorShift = e * 0.10
        }
        return s
    }

    // MARK: 渲染

    public static func render(_ ctx: GenreRenderContext, ledCount: Int) -> [RGB] {
        let n = max(1, ledCount)
        let m = ctx.profile.motion
        let sh = ctx.shared
        let sat = min(max(sh.saturation * m.paletteSaturation, 0), 1.6)
        let stops = GenrePalette.stops(ctx.profile.colors, saturation: sat)
        let accentIndex = min(max(m.impactAccentIndex, 0), max(ctx.profile.colors.count - 1, 0))
        let accentChroma: RGB
        if ctx.profile.colors.isEmpty {
            accentChroma = RGB(r: 1, g: 1, b: 1)
        } else {
            accentChroma = GenrePalette.chroma(ctx.profile.colors[accentIndex].rgb.withSaturation(sat))
        }
        let master = min(max(sh.masterBrightness, 0), RedEngineSettings.maxMasterBrightness)

        let idle = ctx.state == .idle
        let drop = ctx.state == .dropImpact
        let effSens = min(max(sh.sensitivity * ctx.sensitivityScale, 0.2), 4.0)
        let lowSens = effSens * m.lowResponse

        // 速度：全局 speed × Profile × 状态
        var speedF = sh.speed * (idle ? m.idleSpeedScale : 1)
        if ctx.buildAmount > 0.001 { speedF *= 1 + m.buildSpeedUp * ctx.buildAmount }
        if ctx.breakAmount > 0.001 { speedF *= 1 - (1 - m.breakSpeed) * ctx.breakAmount }
        speedF = min(max(speedF, 0.04), 4.0)

        let tailBase = 0.5 * sh.tailLength + 0.5 * m.tailLength
        let tail = min(max(0.18 + 0.62 * tailBase, 0.08), 0.95)
        let front: Float = 0.035 + 0.10 * (1 - m.flowStiffness)

        // DROP 包络
        var impact = ImpactShape()
        if drop {
            impact = impactShape(m.impact, age: ctx.dropAge, duration: m.impactDuration, flashAllowed: ctx.flashAllowed && m.impactFlash)
            impact.boost *= m.impactStrength
            impact.accent *= min(m.impactStrength, 1.2)
        }

        // 预热：追逐光点 / 流动波的波头
        let waveCount = max(m.waveCount, 1)
        let flowAmountExtra = impact.flowAdd
        let chaseAmount = m.grooveChase + impact.chase
        let chaseCount = max(m.chaseCount, 0)
        let chaseTail = max(0.05, min(0.9, tail * 0.75))
        let chaseSpeed = m.chaseSpeed * speedF

        var out = [RGB](repeating: .black, count: n)
        let inv = 1 / Float(max(n - 1, 1))
        let t = ctx.time

        // 低频滚动波（Bass 能量驱动）
        let bassAmount = ctx.bass * (0.45 + 0.55 * ctx.energySlow)
        let flowSpeed = m.flowSpeed * speedF
        let breathRate: Float = idle ? m.idleBreathRate : 0.11
        let breathWave = 0.5 + 0.5 * sinf(2 * Float.pi * breathRate * t)
        let elasticOsc = 1 + 0.35 * m.pulseElastic * sinf(ctx.kickAge * 26)
        let roughTail = min(max(tail, 0.08), 0.95)

        for i in 0..<n {
            let x = Float(i) * inv
            let dCenter = abs(2 * x - 1)   // 0 = 中心，1 = 两端
            let dEdge = 1 - dCenter        // 0 = 两端，1 = 中心
            let zone = x < 1.0 / 3.0 ? 0 : (x < 2.0 / 3.0 ? 1 : 2)

            // ---------- 流动坐标 ----------
            var coord = x
            switch m.flowDirection {
            case .forward: coord = x
            case .reverse: coord = 1 - x
            case .alternate: coord = ctx.barAlternate >= 0 ? x : 1 - x
            case .mirrored: coord = x < 0.5 ? x * 2 : (1 - x) * 2
            }

            // ---------- 流动场 F ----------
            var F: Float = 0
            for k in 0..<waveCount {
                let off = Float(k) / Float(waveCount)
                let h = frac(off + t * flowSpeed * (1 + 0.06 * Float(k % 2)))
                F += waveProfile(head: h, pixel: coord, tailLen: roughTail, front: front)
            }
            F /= Float(waveCount)

            // 低频滚动波：速度更慢、尾迹更长，由 Bass 能量点亮
            var Fbass: Float = 0
            if m.grooveBassWave > 0.001 && ctx.bass > 0.001 {
                let hb = frac(0.31 + t * flowSpeed * 0.55)
                Fbass = waveProfile(head: hb, pixel: coord, tailLen: min(0.95, roughTail * 1.35), front: 0.12)
            }

            // ---------- 脉冲场 P ----------
            var P: Float = 0
            let pw = max(m.pulseWidth, 0.04)
            switch m.pulsePattern {
            case .centerOut:
                let ringR = min(ctx.kickAge * 2.6, 1.7)
                let ring = expf(-powf((dCenter - ringR) / pw, 2))
                P = 0.55 * ctx.kickEnv + 0.45 * ctx.kickEnv * ring + 0.25 * ctx.kickEnv * expf(-dCenter * 5)
            case .inward:
                let ringR = min(ctx.kickAge * 2.4, 1.5)
                let ring = expf(-powf((dEdge - ringR) / pw, 2))
                P = 0.45 * ctx.kickEnv + 0.50 * ctx.kickEnv * ring
            case .whole:
                P = ctx.kickEnv * (0.92 + 0.08 * sinf(x * Float.pi))
            case .stagger:
                let leftWeight = 1 - smoothStep((x - 0.42) / 0.16)
                let rightWeight = 1 - leftWeight
                P = ctx.sideAEnv * leftWeight + ctx.sideBEnv * rightWeight
            case .none:
                P = 0
            }
            // 弹性回弹（Kick 后 1–2 次小回弹）
            let pulseDrive = P * elasticOsc

            // ---------- 追逐场 C ----------
            var C: Float = 0
            if chaseAmount > 0.001 && chaseCount > 0 {
                if m.chaseSpan >= 0.9 {
                    for k in 0..<chaseCount {
                        let kf = Float(k)
                        let dir: Float
                        switch m.chaseDirection {
                        case .forward: dir = 1
                        case .reverse: dir = -1
                        case .both: dir = (k % 2 == 0) ? 1 : -1
                        }
                        let head = frac(kf / Float(chaseCount) + dir * t * chaseSpeed)
                        C = max(C, waveProfile(head: head, pixel: x, tailLen: chaseTail, front: 0.05))
                    }
                } else {
                    // 短距离追逐：光点在固定起点附近来回扫过一小段（span 为扫过长度），两端渐隐
                    for k in 0..<chaseCount {
                        let kf = Float(k)
                        let start = frac(0.12 + kf / Float(chaseCount) + 0.25 * (zone == 2 ? 1 : 0))
                        let dir: Float
                        switch m.chaseDirection {
                        case .forward: dir = 1
                        case .reverse: dir = -1
                        case .both: dir = (k % 2 == 0) ? 1 : -1
                        }
                        let u = frac(t * chaseSpeed * 0.7 + kf * 0.41)
                        let env = powf(max(sinf(u * Float.pi), 0), 0.7)
                        let pos = frac(start + dir * (u - 0.5) * m.chaseSpan)
                        C = max(C, waveProfile(head: pos, pixel: x, tailLen: chaseTail * 0.55, front: 0.05) * env)
                    }
                }
            }

            // ---------- 高频余烬 ----------
            var S: Float = 0
            if m.grooveSparkle > 0.01 && ctx.high > 0.02 && !idle {
                let rate = 9.0 * (0.5 + speedF)
                let n1 = noise1(x * 26 + t * rate)
                let n2 = noise1(x * 53 - t * rate * 1.7 + 19.0)
                let sp = max(0, n1 * 0.6 + n2 * 0.5 - 0.52) * 3.2
                S = min(1, sp) * ctx.high * m.grooveSparkle * 2.2
            }

            // ---------- 颜色环位置（位置 + 流动 + 脉冲 + 追逐 + 能量偏移） ----------
            var pos = t * m.colorDriftSpeed * (0.6 + 0.4 * sh.speed)
                + x * m.colorSpread
                + 0.28 * F
                + 0.22 * pulseDrive
                + 0.18 * C
                + ctx.energySlow * m.energyColorShift
                + impact.colorShift
                + (zone == 1 ? 0.015 : 0)

            // ---------- 亮度 v ----------
            var v: Float
            if idle {
                let breath = 0.5 + 0.5 * sinf(2 * Float.pi * m.idleBreathRate * t)
                let level = m.idleLevel * (1 - m.idleBreath * 0.6 + m.idleBreath * 0.6 * breath)
                v = level + level * m.idleFlow * F * (0.85 + 0.30 * breath)
                v *= sh.energy * ctx.profile.brightnessTrim
            } else {
                // 叠加各层
                let flowGain: Float = 1 + flowAmountExtra
                let chaseGain: Float = 1 + (impact.chase > 0 ? impact.chase / max(m.grooveChase + 0.001, 0.001) * 0.6 : 0)
                // contScale：连续层（底光 / 流动 / 低频波 / 追逐）整体留余量，
                // 让瞬态脉冲与 DROP 才有抬升空间，避免整条灯带长期顶满。
                let cont: Float = 0.58
                v = m.grooveBase * cont
                    + m.grooveFlow * F * flowGain * (0.72 + 0.28 * ctx.energySlow) * cont
                    + m.grooveBassWave * Fbass * bassAmount * lowSens * cont
                    + pulseDrive * m.groovePulse * (0.55 + 0.45 * ctx.lowFlux * lowSens)
                    + chaseAmount * C * chaseGain * (0.55 + 0.45 * ctx.energySlow) * cont
                    + S
                // 呼吸
                v *= 1 - m.grooveBreath * 0.5 + m.grooveBreath * 0.5 * breathWave
                // 人声（中频代理）提亮
                v *= 1 + m.vocalLift * ctx.mid
                // 整体能量 / 全局 energy / 自定义亮度
                v *= (0.72 + 0.28 * ctx.energySlow) * sh.energy * ctx.profile.brightnessTrim
                // BUILD / BREAK
                if ctx.buildAmount > 0.001 { v *= 1 + m.buildGain * ctx.buildAmount }
                if ctx.breakAmount > 0.001 { v *= 1 - (1 - m.breakLevel) * ctx.breakAmount }
                // 暗场留白：没有 hit 时压暗（Hip-Hop）
                if m.darkGap > 0.001 {
                    let hit = max(ctx.kickEnv, max(min(C * 1.2, 1), ctx.transientEnv * 0.65))
                    v *= 1 - m.darkGap * (1 - clamp01(hit))
                }
                // DROP
                if drop {
                    let spatial: Float = 0.74 + 0.26 * expf(-powf((dCenter - min(ctx.dropAge * 1.4, 1.15)) / 0.3, 2))
                    v += impact.boost * spatial
                    if impact.flash > 0 { v += impact.flash * 0.30 }
                    pos += impact.colorShift
                }
            }

            // ---------- 颜色 ----------
            let rawChroma = GenrePalette.color(at: pos, stops: stops, saturation: sat)
            let chroma = GenrePalette.chroma(rawChroma)
            var accentMix: Float = 0
            if !idle {
                accentMix = impact.accent
                accentMix += m.transientAccent * ctx.transientEnv * 1.5
                accentMix += impact.flash * 0.55
            }
            accentMix = clamp01(accentMix) * 0.92
            let mixed = RGB.lerp(chroma, accentChroma, accentMix)

            // ---------- 输出（先乘 master，再 soft-clip）----------
            var vv = min(max(v, 0), 1.0) * master
            vv = softClip(vv)
            out[i] = RGB(r: mixed.r * vv, g: mixed.g * vv, b: mixed.b * vv)
        }
        return out
    }
}

// MARK: - Genre 光源引擎（统一状态机 + 统一渲染器；Tech House 内置复用 RED 引擎）

/// 一个音频分析引擎 + 一个灯光渲染引擎 + 七个风格 Profile + 一个自定义 Profile。
/// 非线程安全：所有 `render` 调用必须在同一个串行队列上。
public final class GenreEngine {

    // MARK: 对外状态

    public private(set) var ledCount: Int
    public private(set) var activeProfile: GenreProfile
    /// 统一四状态（Tech House 内置路径由 RED 引擎的当前场景映射得到）
    public private(set) var state: GenreState = .idle
    /// BUILD（正向）或 BREAK（负向）的平滑量，0..1
    public private(set) var buildAmount: Float = 0
    public private(set) var breakAmount: Float = 0
    public private(set) var isStandbyActive: Bool = true
    /// Tech House 内置路径下，旧 RED 引擎当前场景（供“灯光场景”页与 Dashboard 兼容显示）
    public private(set) var legacyActiveScene: RedScene?
    public private(set) var dropCount: Int = 0
    public private(set) var stateChangeCount: Int = 0
    public private(set) var profileSwitchCount: Int = 0
    public private(set) var flashSuppressedCount: Int = 0

    /// 当前状态的一句话说明（UI 用）
    public var stateDetail: String {
        switch state {
        case .idle: return "待机"
        case .groove: return "律动"
        case .buildBreak:
            if buildAmount >= breakAmount { return "BUILD UP" }
            return "BREAK"
        case .dropImpact: return activeProfile.id == .techHouse && activeProfile.customProfileID == nil ? "RED DROP" : "IMPACT"
        }
    }

    /// Genre 引擎设置（持久化在 AppConfig.genre）
    public var settings: GenreEngineSettings {
        didSet {
            if settings != oldValue { syncProfile() }
        }
    }

    /// 全局共享参数（来自 AppConfig.red：亮度 / 速度 / 灵敏度 / 尾迹 / 平滑度 / 待机静音时间 / 频闪保护）
    public var redSettings: RedEngineSettings

    // MARK: 内部

    private let legacy: RedSceneEngine
    private var legacyApplied: RedEngineSettings?
    private var elapsed: Double = 0

    // 信号
    private var energyFast: Float = 0
    private var energySlow: Float = 0
    private var bassS: Float = 0
    private var midS: Float = 0
    private var highS: Float = 0
    private var lowFluxS: Float = 0
    private var quietTime: Double = 0
    private var audibleTime: Double = 0

    // 节拍 / 包络
    private var kickAge: Float = 10
    private var ageA: Float = 10
    private var ageB: Float = 10
    private var transientAge: Float = 10
    private var lastBeatCount: Int = 0
    private var beatIndex: Int = 0

    // 状态机
    private var candidate: GenreState = .idle
    private var candidateElapsed: Double = 0
    private var wantBuildDirection: Bool = true
    private var dropStart: Double = -100
    private var idleExitAt: Double = -100
    private var nextDropAllowedAt: Double = -100
    private var lastFlashTime: Double = -100
    private var flashAllowedThisDrop: Bool = false

    // Profile 切换平滑
    private var blendFrom: [RGB]?
    private var blendElapsed: Double = 0
    private var blendDuration: Double = 0.8
    private var lastOutput: [RGB] = []

    public init(ledCount: Int = 180, settings: GenreEngineSettings = GenreEngineSettings(), redSettings: RedEngineSettings = RedEngineSettings()) {
        self.ledCount = max(1, ledCount)
        let s = settings.sanitized()
        self.settings = s
        self.redSettings = redSettings
        self.legacy = RedSceneEngine(ledCount: max(1, ledCount), settings: redSettings)
        self.activeProfile = GenreProfiles.profile(for: s)
    }

    public func resize(ledCount: Int) {
        let n = max(1, ledCount)
        guard n != self.ledCount else { return }
        self.ledCount = n
        legacy.resize(ledCount: n)
        blendFrom = nil
        lastOutput = []
    }

    public func reset() {
        elapsed = 0
        energyFast = 0; energySlow = 0; bassS = 0; midS = 0; highS = 0; lowFluxS = 0
        quietTime = 0; audibleTime = 0
        kickAge = 10; ageA = 10; ageB = 10; transientAge = 10
        lastBeatCount = 0; beatIndex = 0
        state = .idle
        candidate = .idle; candidateElapsed = 0
        buildAmount = 0; breakAmount = 0; isStandbyActive = true
        dropStart = -100; nextDropAllowedAt = -100; lastFlashTime = -100
        blendFrom = nil; lastOutput = []
        legacy.reset()
        legacyActiveScene = nil
    }

    // MARK: Profile 同步 / 切换平滑

    private func syncProfile() {
        let newProfile = GenreProfiles.profile(for: settings)
        guard newProfile != activeProfile else { return }
        let old = activeProfile
        activeProfile = newProfile
        profileSwitchCount += 1
        // 从当前输出帧平滑过渡到新 Profile
        if lastOutput.count == ledCount {
            blendFrom = lastOutput
            blendElapsed = 0
            let smooth = Double(min(max(redSettings.transitionSmoothness, 0), 1))
            blendDuration = newProfile.transitionSeconds > 0
                ? Double(newProfile.transitionSeconds)
                : max(RedEngineSettings.minTransitionSeconds, 0.20 + 1.55 * smooth)
        } else {
            blendFrom = nil
        }
        // 从内置 Tech House 切到其他风格：重置四状态机，从 GROOVE/IDLE 重新评估
        if old.id == .techHouse || newProfile.id == .techHouse {
            candidate = state
            candidateElapsed = 0
        }
    }

    private func applyProfileBlend(frame: [RGB], dt: Double) -> [RGB] {
        guard let from = blendFrom, from.count == frame.count else {
            blendFrom = nil
            return frame
        }
        blendElapsed += dt
        let p = Float(min(max(blendElapsed / max(blendDuration, 0.05), 0), 1))
        if p >= 1 {
            blendFrom = nil
            return frame
        }
        let k = p * p * (3 - 2 * p)
        var out = frame
        for i in 0..<frame.count {
            out[i] = RGB.lerp(from[i], frame[i], k)
        }
        return out
    }

    // MARK: 渲染入口

    public func render(_ input: RenderInput) -> [RGB] {
        let dt = Double(min(max(input.dt, 0.001), 0.1))
        elapsed += dt
        let shared = redSettings.sanitized()

        // ---------- 内置 Tech House：复用现有 RED PSYCHEDELIC 引擎（保留 BLOOD FLOW / RED PULSE / ACID TRANCE / FIRE CHASER / RED DROP / INFERNO / 三种待机）----------
        if activeProfile.id == .techHouse && activeProfile.customProfileID == nil {
            // 旧 RED 引擎不读这些平滑量，但持续更新它们，
            // 这样从 Tech House 切到其它风格时不会把“能量从 0 爬升”误判成 Build/Drop。
            updateSignals(input, dt: dt)
            return renderTechHouseLegacy(input, shared, dt: dt)
        }

        // ---------- 其余 6 个内置风格 + Custom：统一渲染器 ----------
        updateSignals(input, dt: dt)
        updateState(input, dt: dt, shared: shared)
        updateTransitionAmounts(input, dt: dt)

        let m = activeProfile.motion
        let effSens = min(max(shared.sensitivity * activeProfile.sensitivityScale, 0.2), 4.0)
        let decay = m.pulseDecay * (0.70 + 0.30 * min(effSens, 2.0))
        let kickEnv = expf(-kickAge * decay)
        let aEnv = expf(-ageA * decay)
        let bEnv = expf(-ageB * decay)
        let trEnv = expf(-transientAge * 8.0)

        let barIdx = input.beat.beatCount / 4
        let barAlt: Float = (barIdx % 2 == 0) ? 1 : -1

        let ctx = GenreRenderContext(
            time: Float(elapsed),
            profile: activeProfile,
            shared: shared,
            state: state,
            buildAmount: buildAmount,
            breakAmount: breakAmount,
            kickEnv: kickEnv,
            kickAge: kickAge,
            sideAEnv: aEnv,
            sideBEnv: bEnv,
            energyFast: energyFast,
            energySlow: energySlow,
            bass: bassS,
            mid: midS,
            high: highS,
            lowFlux: lowFluxS,
            transientEnv: trEnv,
            barAlternate: barAlt,
            dropAge: state == .dropImpact ? Float(elapsed - dropStart) : 0,
            flashAllowed: flashAllowedThisDrop,
            sensitivityScale: activeProfile.sensitivityScale
        )
        let frame = GenreFieldRenderer.render(ctx, ledCount: ledCount)
        let out = applyProfileBlend(frame: frame, dt: dt)
        lastOutput = out
        isStandbyActive = state == .idle
        return out
    }

    private func renderTechHouseLegacy(_ input: RenderInput, _ shared: RedEngineSettings, dt: Double) -> [RGB] {
        var s = shared
        var p = GenreProfiles.techHousePalette
        p.direction = shared.palette.direction
        p.saturation = shared.palette.saturation
        s.palette = p.sanitized()
        s.mode = settings.autoLighting ? .auto : .manual
        if legacyApplied != s {
            legacy.settings = s
            legacyApplied = s
        }
        legacy.resize(ledCount: ledCount)
        let frame = legacy.render(input)
        legacyActiveScene = legacy.activeScene

        let prev = state
        if legacy.isStandbyActive {
            state = .idle
        } else {
            switch legacy.activeScene {
            case .redPulse: state = .groove
            case .redDrop: state = .dropImpact
            case .fireChaser, .inferno: state = .buildBreak
            case .acidTrance: state = .buildBreak
            case .bloodFlow: state = settings.autoLighting ? .groove : .idle
            case .darkAmbient, .redBreathing: state = .idle
            }
        }
        let isBreak = (state == .buildBreak) && legacy.activeScene == .acidTrance
        buildAmount = (state == .buildBreak && !isBreak) ? 1 : 0
        breakAmount = isBreak ? 1 : 0
        if prev == .idle && state != .idle { idleExitAt = elapsed }
        if state != prev {
            stateChangeCount += 1
            if state == .dropImpact { dropCount += 1 }
        }
        isStandbyActive = state == .idle
        let out = applyProfileBlend(frame: frame, dt: dt)
        lastOutput = out
        return out
    }

    // MARK: 信号平滑

    private func updateSignals(_ input: RenderInput, dt: Double) {
        let f = input.features
        let active = !f.isSilent && f.rmsDB > -48
        if active {
            audibleTime += dt
            quietTime = 0
        } else {
            quietTime += dt
            audibleTime = 0
        }
        let e: Float = active ? min(max((f.rmsDB + 50) / 40, 0), 1) : 0
        energyFast += (e - energyFast) * Float(1 - exp(-dt / 0.30))
        energySlow += (e - energySlow) * Float(1 - exp(-dt / 1.2))

        let kFast = Float(1 - exp(-dt / 0.06))
        let kMed = Float(1 - exp(-dt / 0.15))
        bassS += ((active ? min(max(f.bass, 0), 1) : 0) - bassS) * kMed
        lowFluxS += ((active ? min(max(f.lowFlux, 0), 1) : 0) - lowFluxS) * kFast
        midS += ((active ? min(max(f.mid, 0), 1) : 0) - midS) * kMed
        highS += ((active ? min(max(f.high, 0), 1) : 0) - highS) * kMed

        let d = Float(dt)
        kickAge = min(kickAge + d, 10)
        ageA = min(ageA + d, 10)
        ageB = min(ageB + d, 10)
        transientAge = min(transientAge + d, 10)

        if active {
            let newBeat = input.beat.beatJustOccurred || (input.beat.beatCount != lastBeatCount && input.beat.beatCount > 0)
            if newBeat {
                beatIndex += 1
                lastBeatCount = input.beat.beatCount
                kickAge = 0
                if beatIndex % 2 == 0 { ageA = 0 } else { ageB = 0 }
            } else if input.beat.beatCount != lastBeatCount {
                lastBeatCount = input.beat.beatCount
            }
            // 切分/补拍的低频冲击（不依赖节拍跟踪）
            if f.lowFlux > 0.55 && kickAge > 0.14 { kickAge = 0 }
            if f.transient > 0.5 { transientAge = 0 }
        } else {
            lastBeatCount = input.beat.beatCount
        }
    }

    // MARK: 统一四状态机（IDLE / GROOVE / BUILD·BREAK / DROP·IMPACT）

    private func updateState(_ input: RenderInput, dt: Double, shared: RedEngineSettings) {
        let active = audibleTime > 0

        if !active {
            if state != .idle && quietTime >= shared.standbySettleSeconds {
                enter(.idle, shared: shared)
            }
            return
        }
        if state == .idle {
            if audibleTime >= 0.10 {
                idleExitAt = elapsed
                enter(.groove, shared: shared)
            }
            return
        }
        // Auto Lighting 关闭：锁定 GROOVE（Tech House 内置路径走 RED 引擎的 MANUAL 场景）
        if !settings.autoLighting {
            if state != .groove { enter(.groove, shared: shared) }
            return
        }

        let trend = energyFast - energySlow
        let section = input.section.section

        // ---- DROP / IMPACT ----
        if state == .dropImpact {
            let dAge = elapsed - dropStart
            let minHold = max(Double(activeProfile.motion.impactDuration) * 0.55, 0.8)
            let maxHold = Double(activeProfile.motion.impactDuration) + 1.6
            let stillDrop = section == .drop && dAge < maxHold
            if dAge >= minHold && !stillDrop {
                enter(.groove, shared: shared)
            }
            return
        }

        let intensity = max(input.section.intensity, energySlow)
        let locked = input.beat.locked || input.beat.isStable
        // 段落 Drop 只在其“刚进入”的 2 秒窗口内触发一次强调；
        // 持续高能段落不会每到冷却结束就反复进入 DROP（新的能量爆发仍可通过 burst 再触发）。
        let freshDropSection = input.section.timeInSection <= 2.0
        let sectionDrop = section == .drop && input.section.intensity >= 0.45 && freshDropSection
        // 音乐从静音恢复后的前 3 秒：只允许按段落标注进入 Build/Break，
        // 不用能量趋势/能量爆发（避免“刚开播能量从 0 爬升”被误判成 Build 或 Drop）。
        let settled = elapsed - idleExitAt >= 3.0
        let burst = settled && trend > 0.22 && energyFast > 0.52 && intensity >= 0.58 && locked
        if elapsed >= nextDropAllowedAt && (sectionDrop || burst) {
            enter(.dropImpact, shared: shared)
            dropStart = elapsed
            dropCount += 1
            return
        }

        // ---- BUILD / BREAK / GROOVE ----
        let sectionBuild = section == .buildUp
        let sectionBreak = section == .breakSection || section == .ambient
        let rising = sectionBuild || (settled && trend > 0.06 && energyFast > 0.30)
        let falling = sectionBreak || (settled && trend < -0.06)

        var target: GenreState = .groove
        var wantBuild = true
        if rising && !falling {
            target = .buildBreak
            wantBuild = true
        } else if falling && !rising {
            target = .buildBreak
            wantBuild = false
        }

        // 滞回：已在 BUILD 时，只有明确转负才切到 BREAK；已在 BREAK 时需要明确转正才切 BUILD
        if state == .buildBreak && target == .buildBreak {
            if wantBuildDirection {
                if !rising && trend < 0.015 { target = .groove }
            } else {
                if !falling && trend > -0.015 { target = .groove }
            }
        }

        if candidate != target {
            candidate = target
            candidateElapsed = 0
        } else {
            candidateElapsed += dt
        }
        let dwell: Double = target == .buildBreak ? 0.40 : 0.70
        if candidateElapsed >= dwell {
            if state != target {
                wantBuildDirection = wantBuild
                enter(target, shared: shared)
            } else if target == .buildBreak {
                wantBuildDirection = wantBuild
            }
        }
    }

    private func enter(_ s: GenreState, shared: RedEngineSettings) {
        guard s != state else { return }
        state = s
        stateChangeCount += 1
        candidate = s
        candidateElapsed = 0
        if s == .dropImpact {
            flashAllowedThisDrop = false
            if activeProfile.motion.impactFlash {
                if shared.strobeProtection && elapsed - lastFlashTime < 0.30 {
                    flashSuppressedCount += 1
                } else {
                    flashAllowedThisDrop = true
                    lastFlashTime = elapsed
                }
            }
            nextDropAllowedAt = elapsed + Double(activeProfile.motion.impactCooldown)
        } else {
            flashAllowedThisDrop = false
        }
    }

    private func updateTransitionAmounts(_ input: RenderInput, dt: Double) {
        let trend = energyFast - energySlow
        let section = input.section.section
        var bT: Float = 0
        var kT: Float = 0
        if state == .buildBreak {
            if wantBuildDirection {
                let fromSection: Float = section == .buildUp ? max(input.section.buildProgress, 0.35) : 0.30
                bT = min(max(trend / 0.20, fromSection), 1)
            } else {
                let fromSection: Float = (section == .breakSection || section == .ambient) ? 0.90 : 0.35
                kT = min(max(-trend / 0.20, fromSection), 1)
            }
        }
        let k = Float(1 - exp(-dt / 0.35))
        buildAmount += (bT - buildAmount) * k
        breakAmount += (kT - breakAmount) * k
    }

    // MARK: 静态预览（Genre Studio 卡片的小型动态预览，无状态）

    /// 用同一套渲染器为 Profile 生成一帧 48 像素的 GROOVE 预览（合成 124 BPM 心跳信号）。
    public static func previewFrame(_ profile: GenreProfile, time: Float, ledCount: Int = 48) -> [RGB] {
        var shared = RedEngineSettings()
        shared.masterBrightness = 0.90
        shared.speed = 1.0
        shared.energy = 1.0
        shared.sensitivity = 1.0
        shared.saturation = 1.0
        shared.tailLength = 0.55
        shared.pulseStrength = 1.0
        let m = profile.motion
        let period: Float = 60.0 / 124.0
        let phase = GenreFieldRenderer.frac(time / period)
        let age = phase * period
        let kickEnv = expf(-age * m.pulseDecay)
        let sideA: Float = (Int(time / period) % 2 == 0) ? kickEnv : 0.18 * kickEnv
        let sideB: Float = (Int(time / period) % 2 == 1) ? kickEnv : 0.18 * kickEnv
        let ctx = GenreRenderContext(
            time: time,
            profile: profile,
            shared: shared,
            state: .groove,
            buildAmount: 0,
            breakAmount: 0,
            kickEnv: kickEnv,
            kickAge: age,
            sideAEnv: sideA,
            sideBEnv: sideB,
            energyFast: 0.62,
            energySlow: 0.60,
            bass: 0.62,
            mid: 0.45,
            high: 0.32,
            lowFlux: 0.30,
            transientEnv: 0,
            barAlternate: (Int(time / (period * 4)) % 2 == 0) ? 1 : -1,
            dropAge: 0,
            flashAllowed: false,
            sensitivityScale: profile.sensitivityScale
        )
        return GenreFieldRenderer.render(ctx, ledCount: ledCount)
    }
}
