import Foundation

public struct RenderInput: Sendable {
    public var time: Double
    public var dt: Float
    public var features: AudioFeatures
    public var beat: BeatState
    public var section: SectionState

    public init(time: Double, dt: Float, features: AudioFeatures, beat: BeatState, section: SectionState) {
        self.time = time
        self.dt = dt
        self.features = features
        self.beat = beat
        self.section = section
    }
}

/// 灯光场景引擎：把音频特征 / 节拍 / 段落映射为逐像素 RGB 帧。
/// 6 个场景：Ambient / Groove / Build Up / Drop / Break / Transition。
/// 场景切换时做平滑交叉融合，避免状态抖动与频闪。
public final class LightingSceneEngine {

    public private(set) var ledCount: Int
    public var settings: SceneSettings

    /// 当前渲染的场景（由段落状态映射）
    public private(set) var currentScene: MusicSection = .ambient

    private var sceneStartTime: Double = 0
    private var blendFrom: [RGB] = []
    private var blendElapsed: Double = 0
    private var blendDuration: Double = 0.9
    private var lastFrame: [RGB] = []

    private var smoothedBass: Float = 0
    private var smoothedHigh: Float = 0
    private var smoothedMid: Float = 0
    private var idleScale: Float = 1.0

    public init(ledCount: Int = 300, settings: SceneSettings = SceneSettings()) {
        self.ledCount = max(1, ledCount)
        self.settings = settings
    }

    public func resize(ledCount: Int) {
        let n = max(1, ledCount)
        guard n != self.ledCount else { return }
        self.ledCount = n
        blendFrom = []
        lastFrame = []
    }

    public func reset() {
        blendFrom = []
        lastFrame = []
        currentScene = .ambient
        sceneStartTime = 0
        smoothedBass = 0; smoothedHigh = 0; smoothedMid = 0
        idleScale = 1
    }

    public static func scene(for section: MusicSection) -> MusicSection {
        switch section {
        case .idle, .ambient: return .ambient
        case .groove: return .groove
        case .buildUp: return .buildUp
        case .drop: return .drop
        case .breakSection: return .breakSection
        case .transition: return .transition
        }
    }

    public func render(_ input: RenderInput) -> [RGB] {
        let dt = max(0.001, min(input.dt, 0.1))
        let dts = Float(dt)

        // 特征平滑（避免高频抖动）
        let aFast = 1 - exp(-dts / 0.06)
        smoothedBass += aFast * (input.features.bass - smoothedBass)
        smoothedHigh += aFast * (input.features.high - smoothedHigh)
        smoothedMid += aFast * (input.features.mid - smoothedMid)

        let targetScene = Self.scene(for: input.section.section)
        let idleTarget: Float = input.section.section == .idle ? 0.55 : 1.0
        idleScale += (idleTarget - idleScale) * (1 - exp(-dts / 1.2))

        if targetScene != currentScene {
            blendFrom = lastFrame
            blendElapsed = 0
            blendDuration = Self.blendDuration(from: currentScene, to: targetScene)
            currentScene = targetScene
            sceneStartTime = input.time
        }

        var frame = generate(currentScene, input: input)

        // 全局亮度
        let mb = min(max(settings.masterBrightness, 0), 1)
        if mb < 0.999 {
            for i in frame.indices { frame[i] = frame[i].scaled(mb) }
        }

        // 场景融合
        if !blendFrom.isEmpty && blendDuration > 0 {
            blendElapsed += Double(dt)
            let p = Float(min(blendElapsed / blendDuration, 1))
            let s = p * p * (3 - 2 * p)
            let count = min(frame.count, blendFrom.count)
            for i in 0..<count {
                frame[i] = .lerp(blendFrom[i], frame[i], s)
            }
            if p >= 1 { blendFrom = [] }
        }

        lastFrame = frame
        return frame
    }

    private static func blendDuration(from: MusicSection, to: MusicSection) -> Double {
        if to == .drop { return 0.12 }
        if from == .drop { return 0.9 }
        if to == .transition { return 1.8 }
        if from == .transition { return 1.3 }
        if to == .breakSection { return 1.4 }
        return 0.85
    }

    // MARK: - 场景分发

    private func generate(_ scene: MusicSection, input: RenderInput) -> [RGB] {
        switch scene {
        case .ambient, .idle: return renderAmbient(input)
        case .groove: return renderGroove(input)
        case .buildUp: return renderBuildUp(input)
        case .drop: return renderDrop(input)
        case .breakSection: return renderBreak(input)
        case .transition: return renderTransition(input)
        }
    }

    @inline(__always)
    private func kickEnvelope(_ beat: BeatState, time: Double) -> Float {
        if beat.locked && beat.confidence > 0.3 && beat.bpm > 0 {
            return Float(exp(-beat.phase * 5.0))
        }
        // 没有节拍锁时给一个很弱的慢呼吸，完全不闪
        return 0
    }

    // MARK: Scene 01 Ambient

    private func renderAmbient(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let t = input.time
        var out = [RGB](repeating: .black, count: n)
        let twoPi = 2.0 * Double.pi
        let breath = Float(0.5 + 0.5 * sin(twoPi * t / 9.0))
        let hueBase = Float(0.66 + 0.045 * sin(twoPi * t / 31.0))
        let scale = settings.ambientIntensity * idleScale
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let wave = Float(0.5 + 0.5 * sin(twoPi * (Double(x) * 0.9 - t / 14.0)))
            let v = (0.045 + 0.075 * breath + 0.030 * wave) * scale
            out[i] = .hsv(hueBase + 0.03 * wave + 0.02 * x, 0.85, v)
        }
        return out
    }

    // MARK: Scene 02 Groove

    private func renderGroove(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let t = input.time
        let b = input.beat
        let k = kickEnvelope(b, time: t)
        let bass = smoothedBass
        let high = smoothedHigh
        let chase = Float(b.locked ? b.phase : 0)
        let headWidth: Float = 0.09
        let intensity = settings.grooveIntensity
        var out = [RGB](repeating: .black, count: n)
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            var d = abs(x - chase)
            d = min(d, 1 - d)
            let head = expf(-(d * d) / (headWidth * headWidth))
            var v: Float = 0.15 + 0.32 * bass + 0.48 * k + 0.30 * head * (0.35 + 0.65 * k)
            if i % 2 == 0 { v += 0.22 * high * high }
            v *= intensity
            let hue: Float = 0.57 - 0.06 * bass + 0.025 * head
            out[i] = .hsv(hue, 0.90 - 0.25 * head, min(v, 1))
        }
        return out
    }

    // MARK: Scene 03 Build Up

    private func renderBuildUp(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let p = min(max(input.section.buildProgress, 0), 1)
        let flow = Float(input.time) * (0.4 + 3.4 * p)
        let hueBase: Float = 0.58 + (0.06 - 0.58) * p      // 冷青 → 暖橙
        let pulse = kickEnvelope(input.beat, time: input.time) * (0.20 + 0.55 * p)
        let intensity = settings.buildUpIntensity
        var out = [RGB](repeating: .black, count: n)
        let twoPi = Float(2 * Double.pi)
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let band1 = 0.5 + 0.5 * sin(twoPi * (x * 3.0 - flow))
            let band2 = 0.5 + 0.5 * sin(twoPi * (x * 5.0 + flow * 1.7))
            var v = (0.10 + 0.58 * p) * (0.50 + 0.50 * band1 * band2) + pulse * 0.45
            v *= intensity
            out[i] = .hsv(hueBase + 0.05 * band2 * (1 - p), 0.85, min(v, 1))
        }
        return out
    }

    // MARK: Scene 04 Drop

    private func renderDrop(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let t = Float(input.time)
        let flash = min(max(input.section.dropPulse, 0), 1)
        let k = kickEnvelope(input.beat, time: input.time)
        let bass = smoothedBass
        let hueCycle = t * 0.45
        let intensity = settings.dropIntensity
        var out = [RGB](repeating: .black, count: n)
        let twoPi = Float(2 * Double.pi)
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let chase = powf(0.5 + 0.5 * cos(twoPi * (x * 2.0 - t * 2.4)), 3.0)
            var v = 0.30 + 0.42 * k * (0.45 + 0.55 * bass) + 0.38 * chase + 0.85 * flash * flash
            v = min(v, 1) * intensity
            let hue = fractional(hueCycle + 0.30 * chase + 0.10 * x)
            let sat = 0.88 - 0.68 * min(flash * flash * 1.2, 1)
            out[i] = .hsv(hue, sat, v)
        }
        return out
    }

    // MARK: Scene 05 Break

    private func renderBreak(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let local = input.time - sceneStartTime
        var out = [RGB](repeating: .black, count: n)
        let twoPi = 2.0 * Double.pi
        let slow = Float(0.5 + 0.5 * sin(twoPi * local / 10.0))
        let hue = Float(0.63 + 0.05 * sin(twoPi * local / 17.0))
        let intensity = settings.breakIntensity
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let wave = Float(0.5 + 0.5 * sin(twoPi * (Double(x) * 0.7 - local / 18.0)))
            let v = (0.045 + 0.075 * slow + 0.030 * wave + 0.030 * smoothedMid) * intensity
            out[i] = .hsv(hue + 0.02 * wave, 0.85, v)
        }
        return out
    }

    // MARK: Scene 06 Transition

    private func renderTransition(_ input: RenderInput) -> [RGB] {
        let n = ledCount
        let t = input.time
        var out = [RGB](repeating: .black, count: n)
        let twoPi = 2.0 * Double.pi
        let blend = Float(0.5 + 0.5 * sin(twoPi * t / 9.0))
        let hue = 0.55 + (0.79 - 0.55) * blend + Float(0.02 * sin(twoPi * t / 13.0))
        let speed = 0.22 * (1.0 + 1.5 * Double(smoothedMid))
        let k = kickEnvelope(input.beat, time: t)
        let intensity = settings.transitionIntensity
        for i in 0..<n {
            let x = Float(i) / Float(max(n - 1, 1))
            let wave = Float(0.5 + 0.5 * sin(twoPi * (Double(x) * 1.4 - t * speed)))
            let v = (0.12 + 0.20 * smoothedBass + 0.10 * smoothedMid + 0.16 * wave + 0.14 * k) * intensity
            out[i] = .hsv(hue + 0.02 * wave, 0.82, min(v, 1))
        }
        return out
    }

    @inline(__always)
    private func fractional(_ x: Float) -> Float {
        x - floor(x)
    }
}