import Foundation

public struct SectionConfig: Codable, Equatable, Sendable {
    /// 静音确认时间（秒）
    public var silenceConfirmSeconds: Double = 0.35
    /// 短期响度相对慢速基线跳升多少 dB 判定为 Drop 进入
    public var dropJumpDB: Float = 5.0
    /// 进入 Drop 后强制保持时间
    public var dropHoldSeconds: Double = 3.5
    /// 短期响度相对慢速基线跌落多少 dB 判定为 Break
    public var breakDropDB: Float = 4.5
    /// Build Up 斜率阈值（dB/s）
    public var buildSlopeDBPerSec: Float = 0.85
    /// 段落最小驻留时间（秒）
    public var minDwellSeconds: Double = 1.1
    /// 节拍置信度低于该值且持续一段时间 → Transition
    public var transitionConfidence: Float = 0.30
    public var transitionConfirmSeconds: Double = 2.5
    /// 无稳定节拍且非静音持续该时间后进入 Ambient
    public var ambientConfirmSeconds: Double = 3.0
    /// Build Up 进度满格对应的响度抬升（dB）
    public var buildFullRiseDB: Float = 7.0
    public init() {}
}

/// 音乐动态 / 段落识别。
///
/// 输入每帧的 `AudioFeatures` 与 `BeatState`，输出平滑、带滞回的 `SectionState`。
/// 规则优先级：静音(Idle) > Drop 保持/进入 > Break（带滞回）> Build Up（带滞回）> Transition > Groove > Ambient。
/// 所有切换都要满足最小驻留时间；Drop 与 Idle 可立即切入。
public final class SectionDetector {

    public var config: SectionConfig
    public var silenceThresholdDB: Float

    public private(set) var state = SectionState()

    private var fastDB: Float = -90      // τ ≈ 0.12s
    private var slowDB: Float = -90      // τ ≈ 2.0s
    private var longDB: Float = -90      // τ ≈ 7.0s
    private var lastTime: Double = 0
    private var started = false

    private var silenceTime: Double = 0
    private var lowConfidenceTime: Double = 0
    private var hadBeatLock: Bool = false
    private var dropHoldUntil: Double = -1e9
    private var buildBaselineDB: Float = -90
    private var dbHistory: [Float] = []   // 最近 4.5s 的 fastDB
    private var breakCandidateTime: Double = 0
    private var historyFrameRate: Double = 93.75

    public init(sampleRate: Double, hopSize: Int, config: SectionConfig = SectionConfig(), silenceThresholdDB: Float = -45) {
        self.config = config
        self.silenceThresholdDB = silenceThresholdDB
        self.historyFrameRate = sampleRate / Double(hopSize)
    }

    public func reset() {
        fastDB = -90; slowDB = -90; longDB = -90
        lastTime = 0; started = false
        silenceTime = 0; lowConfidenceTime = 0; hadBeatLock = false
        dropHoldUntil = -1e9; buildBaselineDB = -90
        dbHistory.removeAll()
        breakCandidateTime = 0
        state = SectionState()
    }

    @discardableResult
    public func process(_ f: AudioFeatures, beat: BeatState) -> SectionState {
        let now = f.time
        let dt: Double
        if !started {
            dt = 1.0 / historyFrameRate
            started = true
            fastDB = f.rmsDB
            slowDB = f.rmsDB
            longDB = f.rmsDB
        } else {
            dt = max(0, min(now - lastTime, 0.25))
        }
        lastTime = now
        let dts = Float(max(dt, 1e-4))

        // 指数平滑（时间常数）
        fastDB += (1 - exp(-dts / 0.12)) * (f.rmsDB - fastDB)
        slowDB += (1 - exp(-dts / 2.0)) * (f.rmsDB - slowDB)
        longDB += (1 - exp(-dts / 7.0)) * (f.rmsDB - longDB)

        // 记录 fastDB 历史（最多 4.5 秒）
        dbHistory.append(fastDB)
        let maxHist = Int(4.5 * historyFrameRate)
        if dbHistory.count > maxHist { dbHistory.removeFirst(dbHistory.count - maxHist) }

        // 静音计时
        if fastDB < silenceThresholdDB {
            silenceTime += dt
        } else {
            silenceTime = 0
        }

        // Drop 脉冲衰减
        state.dropPulse *= Float(exp(-dt / 1.3))
        if state.dropPulse < 0.001 { state.dropPulse = 0 }

        // 节拍锁持续监测
        if beat.locked && beat.confidence >= 0.35 {
            hadBeatLock = true
            lowConfidenceTime = 0
        } else if hadBeatLock && fastDB > -34 {
            lowConfidenceTime += dt
        } else {
            lowConfidenceTime = 0
        }

        let time = now
        let prevSection = state.section
        var next: MusicSection = state.section
        let jump = fastDB - slowDB
        let slope = slopeDBPerSec()
        if fastDB < slowDB - config.breakDropDB && fastDB > silenceThresholdDB && fastDB < -16 {
            breakCandidateTime += dt
        } else {
            breakCandidateTime = 0
        }

        // ---------- 规则评估 ----------
        if silenceTime >= config.silenceConfirmSeconds {
            next = .idle
        } else if time < dropHoldUntil {
            next = .drop
        } else if jump > config.dropJumpDB && fastDB > -24 {
            // Drop 进入：快速切入并记录爆发脉冲
            dropHoldUntil = time + config.dropHoldSeconds
            state.dropPulse = 1
            next = .drop
        } else if state.section == .breakSection && fastDB < slowDB - config.breakDropDB * 0.45 && fastDB > silenceThresholdDB {
            // Break 滞回：已处于 Break 时，只要仍明显低于慢速基线就保持，避免被节拍残留拉回 Groove
            next = .breakSection
        } else if breakCandidateTime >= 0.8 && fastDB < slowDB - config.breakDropDB && fastDB > silenceThresholdDB && fastDB < -16 {
            next = .breakSection
        } else if buildState(slope: slope) != nil {
            next = .buildUp
            if prevSection != .buildUp {
                buildBaselineDB = min(longDB, fastDB - 0.5)
            }
        } else if lowConfidenceTime >= config.transitionConfirmSeconds && fastDB > -32 {
            next = .transition
        } else if beat.locked && beat.confidence >= 0.38 {
            next = .groove
        } else {
            next = .ambient
        }

        // ---------- 驻留与切换 ----------
        let elapsed = state.timeInSection + dt
        if next != state.section {
            let bypassDwell = next == .drop || next == .idle || state.section == .idle || state.section == .drop || next == .breakSection || next == .buildUp
            if elapsed >= config.minDwellSeconds || bypassDwell {
                state.section = next
                state.timeInSection = 0
                if next == .transition {
                    hadBeatLock = true
                    lowConfidenceTime = 0
                }
            } else {
                state.timeInSection = elapsed
            }
        } else {
            state.timeInSection = elapsed
        }

        // ---------- 派生量 ----------
        let intensity = min(max((fastDB + 45) / 30, 0), 1)
        state.intensity = intensity

        // Build Up 进度
        if state.section == .buildUp {
            let rise = fastDB - buildBaselineDB
            let target = min(max(rise / config.buildFullRiseDB, 0), 1)
            state.buildProgress += (target - state.buildProgress) * min(1, dts * 3)
        } else {
            state.buildProgress *= Float(exp(-dt / 1.2))
            if state.buildProgress < 0.01 { state.buildProgress = 0 }
        }

        if state.section == .transition && beat.locked && beat.confidence >= 0.45 {
            hadBeatLock = true
        }

        return state
    }

    // MARK: - 规则辅助

    /// 最近 ≤4s 的 fastDB 线性回归斜率（dB/s）
    private func slopeDBPerSec() -> Float {
        let minCount = Int(1.5 * historyFrameRate)
        guard dbHistory.count >= minCount else { return 0 }
        let windowCount = min(dbHistory.count, Int(4.0 * historyFrameRate))
        let start = dbHistory.count - windowCount
        let n = Double(windowCount)
        var sumX = 0.0, sumY = 0.0, sumXY = 0.0, sumXX = 0.0
        for i in 0..<windowCount {
            let x = Double(i) / historyFrameRate
            let y = Double(dbHistory[start + i])
            sumX += x; sumY += y; sumXY += x * y; sumXX += x * x
        }
        let denom = n * sumXX - sumX * sumX
        guard abs(denom) > 1e-9 else { return 0 }
        return Float((n * sumXY - sumX * sumY) / denom)
    }

    /// Build Up 判定（含滞回）。
    private func buildState(slope: Float) -> Bool? {
        let loudEnough = fastDB > silenceThresholdDB + 3
        guard loudEnough else { return nil }
        if state.section == .buildUp {
            // 已经在 Build Up：能量仍高于进入基线，且没有停止抬升 → 保持
            let stillAbove = fastDB > buildBaselineDB + 1.0
            let stillRising = slope > config.buildSlopeDBPerSec * 0.35
            let notAtCeiling = fastDB < -6
            if stillAbove && stillRising && notAtCeiling { return true }
            return nil
        }
        let rising = slope >= config.buildSlopeDBPerSec
        let aboveLong = fastDB - longDB > 0.5
        let notPeak = fastDB < -12
        if rising && aboveLong && notPeak { return false }
        return nil
    }
}