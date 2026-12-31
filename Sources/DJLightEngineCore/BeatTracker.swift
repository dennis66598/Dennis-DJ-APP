import Foundation

public struct BeatConfig: Codable, Equatable, Sendable {
    public var minBPM: Double = 70
    public var maxBPM: Double = 180
    public var preferredBPM: Double = 126
    public var preferredWeight: Double = 0.45
    public var envelopeWindowSeconds: Double = 9.0
    public var phaseWindowSeconds: Double = 7.0
    public var tempoUpdateInterval: Double = 0.4
    public var minConfidence: Float = 0.25
    public var stableConfidence: Float = 0.50
    public var silenceResetSeconds: Double = 3.5
    public var onsetThreshold: Float = 0.12
    public var continuityTolerance: Double = 0.035
    /// 手动 BPM 修正：> 0 时忽略自动速度估计，强制锁定到该 BPM（0 = 自动）
    public var manualBPM: Double = 0

    public init() {}
}

/// 实时节拍跟踪器。
///
/// 输入：频谱分析器每帧产出的 `flux / lowFlux`（自适应归一化 onset 包络）。
/// 方法：
/// 1. 对高通后的 onset 包络做归一化自相关，在 70–180 BPM 的 lag 区间打分
///    （score = r(lag) + 0.5·r(2·lag) + 先验），抛物线插值得到亚帧精度 BPM；
/// 2. 用相位向量法（Σ e^{i·2π·t/P}）估计节拍相位偏移，得到拍内相位与拍点事件；
/// 3. 连续性约束：候选与当前速度偏差 < 3.5% 时平滑跟踪，否则需连续两次一致才接受跳变；
/// 4. 置信度 = 自相关峰值显著性 × 相位一致性，静音后自动衰减解锁。
public final class BeatTracker {

    public let frameRate: Double
    public var config: BeatConfig
    public private(set) var state = BeatState()

    private var times: [Double] = []
    private var env: [Float] = []
    private var hp: [Float] = []
    private var envMean: Double = 0
    private var lastTime: Double = 0

    private var bpm: Double = 0
    private var confidence: Float = 0
    private var period: Double = 0
    private var phaseOffset: Double = 0
    private var phaseCoherence: Float = 0
    private var lastBeatIndex: Int = Int.min
    private var lastBeatTime: Double = 0
    private var beatCount: Int = 0
    private var intervals: [Double] = []

    private var lastTempoUpdate: Double = -1e9
    private var pendingCandidate: Double = 0
    private var candidateStreak: Int = 0
    private var bpmSlow: Double = 0
    private var lastStrongOnset: Double = -1e9

    public init(sampleRate: Double, hopSize: Int, config: BeatConfig = BeatConfig()) {
        self.frameRate = sampleRate / Double(hopSize)
        self.config = config
    }

    public func reset() {
        times.removeAll(keepingCapacity: true)
        env.removeAll(keepingCapacity: true)
        hp.removeAll(keepingCapacity: true)
        envMean = 0
        bpm = 0
        confidence = 0
        period = 0
        phaseOffset = 0
        phaseCoherence = 0
        lastBeatIndex = Int.min
        lastBeatTime = 0
        beatCount = 0
        intervals.removeAll()
        lastTempoUpdate = -1e9
        pendingCandidate = 0
        candidateStreak = 0
        bpmSlow = 0
        lastStrongOnset = -1e9
        state = BeatState()
    }

    /// 每帧调用一次（与 `AudioFeatures` 一一对应）。
    @discardableResult
    public func process(_ f: AudioFeatures) -> BeatState {
        let now = f.time
        let dt = lastTime > 0 ? max(0, min(now - lastTime, 0.25)) : Double(1) / frameRate
        lastTime = now

        // Kick 加权包络：低频通量权重更高，避免 8 分 hi-hat 把节拍周期拉成 1.5 倍
        let onset = min(1.5, 0.5 * f.flux + f.lowFlux)
        // 慢速高通：去掉包络直流，只保留节拍脉冲
        let hpAlpha = 1 - exp(-dt / 0.9)
        envMean += hpAlpha * (Double(onset) - envMean)
        let highPassed = max(0, Double(onset) - envMean * 0.95)

        times.append(now)
        env.append(onset)
        hp.append(Float(highPassed))

        let maxCount = Int(config.envelopeWindowSeconds * frameRate) + 8
        if times.count > maxCount {
            let drop = times.count - maxCount
            times.removeFirst(drop)
            env.removeFirst(drop)
            hp.removeFirst(drop)
        }

        // 只有真正高于慢速均值的瞬态才算“强 onset”，稳态铺底/噪声不会阻止静音解锁
        if highPassed > Double(config.onsetThreshold) {
            lastStrongOnset = now
        }

        // 1) 速度估计
        if now - lastTempoUpdate >= config.tempoUpdateInterval {
            lastTempoUpdate = now
            estimateTempo(now: now)
        }

        // 2) 静音衰减
        let silentFor = now - lastStrongOnset
        if silentFor > config.silenceResetSeconds {
            let decay = Float(exp(-dt * 1.6))
            confidence *= decay
            phaseCoherence *= decay
            if confidence < 0.03 {
                confidence = 0
                bpm = 0
                period = 0
                lastBeatIndex = Int.min
                intervals.removeAll()
            }
        }

        // 3) 相位跟踪与拍点事件
        var justOccurred = false
        if bpm > 0, period > 0, confidence > 0.05 {
            updatePhase(now: now)
            let k = Int(floor((now - phaseOffset) / period))
            if lastBeatIndex == Int.min {
                lastBeatIndex = k
            } else if k > lastBeatIndex {
                // 跨过拍点
                let step = k - lastBeatIndex
                lastBeatIndex = k
                let beatTime = phaseOffset + Double(k) * period
                if beatTime > lastBeatTime {
                    let interval = beatTime - lastBeatTime
                    if interval > period * 0.4 && interval < period * 1.6 {
                        intervals.append(interval)
                        if intervals.count > 8 { intervals.removeFirst() }
                    }
                    lastBeatTime = beatTime
                }
                beatCount += max(1, min(step, 4))
                justOccurred = true
            } else if k < lastBeatIndex - 2 {
                // 相位被重置，重新对齐
                lastBeatIndex = k
            }
        } else {
            period = 0
        }

        // 4) 汇总状态
        var s = BeatState()
        s.bpm = bpm
        s.confidence = min(max(confidence, 0), 1)
        s.locked = bpm > 0 && s.confidence >= config.minConfidence
        s.phase = period > 0 ? fractionalPart((now - phaseOffset) / period) : 0
        s.beatCount = beatCount
        s.barPhase = beatCount % 4
        s.beatJustOccurred = justOccurred
        s.timeSinceLastBeat = lastBeatTime > 0 ? now - lastBeatTime : 999
        s.halfCandidate = bpm > 0 ? bpm / 2 : 0
        s.doubleCandidate = bpm > 0 ? bpm * 2 : 0
        if intervals.count >= 4 {
            let mean = intervals.reduce(0, +) / Double(intervals.count)
            let variance = intervals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(intervals.count)
            let cv = mean > 0 ? sqrt(variance) / mean : 1
            s.isStable = s.confidence >= config.stableConfidence && cv < 0.07
        }
        s.tempoDrift = bpmSlow > 0 ? bpm - bpmSlow : 0
        state = s
        return s
    }

    // MARK: - 速度估计

    private func estimateTempo(now: Double) {
        // 手动 BPM 修正：直接锁定到用户指定速度，不再做自相关估计
        if config.manualBPM > 0 {
            let target = min(max(config.manualBPM, 40), 220)
            if abs(bpm - target) > 0.05 {
                bpm = target
                bpmSlow = target
                period = 60.0 / target
                lastBeatIndex = Int.min
                intervals.removeAll()
                candidateStreak = 0
                pendingCandidate = 0
            }
            if period <= 0 { period = 60.0 / target }
            confidence = max(confidence, config.stableConfidence)
            return
        }
        let available = hp.count
        let minFrames = Int(3.0 * frameRate)
        guard available >= minFrames else { return }

        let maxWindow = Int(8.0 * frameRate)
        let w = min(available, maxWindow)
        let start = available - w
        let e = Array(hp[start..<available])

        var energy = 0.0
        for v in e { energy += Double(v) * Double(v) }
        guard energy > 1e-5 else {
            confidence *= 0.8
            return
        }

        let lagMin = max(2, Int(60.0 / config.maxBPM * frameRate))
        let lagMax = min(w - 10, Int(60.0 / config.minBPM * frameRate) + 2)
        guard lagMax > lagMin + 2 else { return }

        var scores = [Double](repeating: 0, count: lagMax - lagMin + 1)
        var bestScore = -1.0
        var bestIdx = 0

        // 谐波梳状评分：r(lag)+r(2lag)+r(3lag)+r(4lag) 的加权平均。
        // 不能只用 r(lag)+0.5·r(2lag)：那样 1.5 倍拍长（2lag=3 拍）会因 8 分音符 hi-hat 的相关性被误判为候选。
        let weights: [Double] = [1.0, 0.75, 0.5, 0.35]
        for lag in lagMin...lagMax {
            var comb = 0.0
            var wsum = 0.0
            for (k, wgt) in weights.enumerated() {
                let l = lag * (k + 1)
                if l <= w - 8 {
                    comb += wgt * normalizedAutocorr(e, lag: l)
                    wsum += wgt
                }
            }
            let harmonic = wsum > 0 ? comb / wsum : 0
            let bpmCandidate = 60.0 * frameRate / Double(lag)
            let prior = priorWeight(bpm: bpmCandidate)
            let score = harmonic * (1 - config.preferredWeight + config.preferredWeight * prior)
            scores[lag - lagMin] = score
            if score > bestScore {
                bestScore = score
                bestIdx = lag - lagMin
            }
        }

        // 抛物线插值
        var refinedLag = Double(lagMin + bestIdx)
        if bestIdx > 0 && bestIdx < scores.count - 1 {
            let s0 = scores[bestIdx - 1], s1 = scores[bestIdx], s2 = scores[bestIdx + 1]
            let denom = s0 - 2 * s1 + s2
            if abs(denom) > 1e-9 {
                let delta = 0.5 * (s0 - s2) / denom
                refinedLag += min(max(delta, -0.6), 0.6)
            }
        }
        let candBPM = 60.0 * frameRate / refinedLag

        // 置信度：谐波自相关峰显著性
        let rawConf = min(max((bestScore - 0.10) / 0.55, 0), 1)
        var newConf = Float(rawConf)

        if bpm <= 0 {
            if newConf >= config.minConfidence {
                bpm = candBPM
                bpmSlow = candBPM
                confidence = newConf
            } else {
                confidence = max(confidence, newConf * 0.5)
            }
        } else {
            let rel = abs(candBPM - bpm) / bpm
            if rel < config.continuityTolerance {
                bpm = bpm * 0.55 + candBPM * 0.45
                bpmSlow += (bpm - bpmSlow) * 0.08
                confidence = confidence * 0.6 + newConf * 0.4
                candidateStreak = 0
            } else {
                // 可能是一次真实变速，或半速/倍速误判；需要连续两次一致才跳变
                if abs(candBPM - pendingCandidate) / max(pendingCandidate, 1) < 0.02 {
                    candidateStreak += 1
                } else {
                    pendingCandidate = candBPM
                    candidateStreak = 1
                }
                if candidateStreak >= 2 && newConf >= config.stableConfidence {
                    bpm = candBPM
                    bpmSlow = candBPM
                    confidence = newConf
                    candidateStreak = 0
                    intervals.removeAll()
                    lastBeatIndex = Int.min
                } else {
                    confidence = confidence * 0.85 + newConf * 0.15
                }
            }
        }

        period = bpm > 0 ? 60.0 / bpm : 0
    }

    private func priorWeight(bpm: Double) -> Double {
        let oct = log2(max(bpm, 1) / config.preferredBPM)
        return exp(-(oct * oct) / (2 * 0.30 * 0.30))
    }

    private func normalizedAutocorr(_ e: [Float], lag: Int) -> Double {
        let n = e.count - lag
        guard n > 8 else { return 0 }
        var num = 0.0, d1 = 0.0, d2 = 0.0
        e.withUnsafeBufferPointer { p in
            for i in 0..<n {
                let a = Double(p[i])
                let b = Double(p[i + lag])
                num += a * b
                d1 += a * a
                d2 += b * b
            }
        }
        let den = sqrt(d1 * d2)
        return den > 1e-9 ? num / den : 0
    }

    // MARK: - 相位

    private func updatePhase(now: Double) {
        guard period > 0 else { return }
        let w = min(hp.count, Int(config.phaseWindowSeconds * frameRate))
        guard w > 8 else { return }
        let start = hp.count - w
        let twoPi = 2.0 * Double.pi
        var re = 0.0, im = 0.0, wsum = 0.0
        for i in start..<hp.count {
            let v = Double(hp[i])
            if v <= 0 { continue }
            let ang = twoPi * times[i] / period
            re += v * cos(ang)
            im += v * sin(ang)
            wsum += v
        }
        guard wsum > 1e-6 else { return }
        let ang = atan2(im, re)
        // 圆周平滑（避免 ±P/2 边界跳变）
        let prevAng = phaseOffset / period * twoPi
        let diff = atan2(sin(ang - prevAng), cos(ang - prevAng))
        let blended = prevAng + 0.3 * diff
        var off = blended / twoPi * period
        off = off.truncatingRemainder(dividingBy: period)
        if off >= period / 2 { off -= period }
        if off < -period / 2 { off += period }
        phaseOffset = off
        phaseCoherence = Float(sqrt(re * re + im * im) / wsum)
        // 把相位一致性作为置信度的次要调制（不超过 25%）
        if phaseCoherence < 0.25 {
            confidence *= 0.99
        }
    }

    private func fractionalPart(_ x: Double) -> Double {
        let f = x - floor(x)
        return f < 0 ? f + 1 : f
    }
}