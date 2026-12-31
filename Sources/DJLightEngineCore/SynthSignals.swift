import Foundation

/// 合成测试信号（用于单元测试与内置自检，不参与真实音频链路）。
public enum SynthSignals {

    public static func silence(seconds: Double, sampleRate: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * sampleRate))
    }

    public static func sine(frequency: Double, seconds: Double, sampleRate: Double, amplitude: Float = 0.5) -> [Float] {
        let n = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: n)
        let w = 2.0 * Double.pi * frequency / sampleRate
        for i in 0..<n {
            out[i] = amplitude * Float(sin(w * Double(i)))
        }
        return out
    }

    /// 简易 LCG 白噪声（确定性，便于测试）
    public static func noise(seconds: Double, sampleRate: Double, amplitude: Float = 0.3, seed: UInt64 = 12345) -> [Float] {
        let n = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: n)
        var state = seed &* 6364136223846793005 &+ 1442695040888963407
        for i in 0..<n {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let v = Float((state >> 33) & 0x7FFFFFFF) / Float(0x7FFFFFFF)
            out[i] = (v * 2 - 1) * amplitude
        }
        return out
    }

    /// 4/4 四踩测试音轨：Kick（正弦扫频衰减）+ 8 分音符 Hi-hat + 持续 Sub Bass + 中频铺底。
    /// 用于验证 BPM / 节拍相位识别在 118–140 BPM 的表现。
    public static func clickTrack(
        bpm: Double,
        seconds: Double,
        sampleRate: Double,
        amplitude: Float = 0.65,
        hatLevel: Float = 0.10,
        bassLevel: Float = 0.22,
        padLevel: Float = 0.05
    ) -> [Float] {
        let total = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: total)
        let beatDur = 60.0 / bpm
        let twoPi = 2.0 * Double.pi

        // 1) 4-on-floor kick + 8 分 hi-hat
        var beat = 0
        while Double(beat) * beatDur < seconds {
            let beatStart = Double(beat) * beatDur
            let startSample = Int(beatStart * sampleRate)
            let kickLen = Int(0.22 * sampleRate)
            for j in 0..<kickLen {
                let idx = startSample + j
                if idx >= total { break }
                let t = Double(j) / sampleRate
                let env = exp(-t / 0.055)
                let phase = twoPi * (48.0 * t + 120.0 * 0.018 * (1 - exp(-t / 0.018)))
                out[idx] += amplitude * Float(env * sin(phase))
            }
            // 反拍 hi-hat（8 分）
            let hatStart = Int((beatStart + beatDur * 0.5) * sampleRate)
            let hatLen = Int(0.035 * sampleRate)
            var noiseState = UInt64(beat &+ 7) &* 0x9E3779B97F4A7C15
            var last: Float = 0
            for j in 0..<hatLen {
                let idx = hatStart + j
                if idx >= total { break }
                noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
                let r = Float((noiseState >> 33) & 0x7FFFFFFF) / Float(0x7FFFFFFF) * 2 - 1
                let t = Double(j) / sampleRate
                // 简单高通：差分
                let hp = r - last
                last = r
                out[idx] += hatLevel * Float(exp(-t / 0.012)) * hp
            }
            beat += 1
        }

        // 2) 持续 sub bass（每拍一个音，带轻微包络）
        if bassLevel > 0 {
            let f = 55.0
            for i in 0..<total {
                let t = Double(i) / sampleRate
                let beatPhase = (t.truncatingRemainder(dividingBy: beatDur)) / beatDur
                let env = 0.6 + 0.4 * exp(-beatPhase * 3.0)
                out[i] += bassLevel * Float(env) * Float(sin(twoPi * f * t))
            }
        }

        // 3) 中频铺底和弦（轻微）
        if padLevel > 0 {
            let freqs = [220.0, 277.18, 329.63]
            for i in 0..<total {
                let t = Double(i) / sampleRate
                var v = 0.0
                for f in freqs { v += sin(twoPi * f * t) }
                out[i] += padLevel * Float(v / 3.0)
            }
        }

        // 软限幅，避免叠加溢出
        for i in 0..<total {
            out[i] = tanhf(out[i] * 1.15) * 0.9
        }
        return out
    }

    /// 分段测试轨：若干秒的“稳定 groove → 渐强 → 高潮爆发 → 间奏 → 静音”
    public static func structuredTrack(sampleRate: Double) -> (samples: [Float], marks: [(name: String, time: Double)]) {
        let bpm = 126.0
        let beatDur = 60.0 / bpm
        var samples: [Float] = []
        var marks: [(String, Double)] = []

        func append(_ part: [Float], name: String) {
            marks.append((name, Double(samples.count) / sampleRate))
            samples.append(contentsOf: part)
        }

        // 0-12s: 稳定 groove
        let groove = clickTrack(bpm: bpm, seconds: 12, sampleRate: sampleRate)
        append(groove, name: "groove")

        // 12-20s: build up —— 每拍能量递增，高频逐渐变密
        let buildLen = 8.0
        let buildN = Int(buildLen * sampleRate)
        var build = [Float](repeating: 0, count: buildN)
        var lcg: UInt64 = 0x1234ABCD
        for i in 0..<buildN {
            let t = Double(i) / sampleRate
            let frac = t / buildLen
            let beatPhase = (t.truncatingRemainder(dividingBy: beatDur)) / beatDur
            let kick = exp(-beatPhase * 18.0)
            let bass = sin(2.0 * Double.pi * 60.0 * t)
            lcg = lcg &* 6364136223846793005 &+ 1442695040888963407
            let noise = Float((lcg >> 33) & 0x7FFFFFFF) / Float(0x7FFFFFFF) * 2 - 1
            let level = Float(0.10 + 0.42 * frac)
            let hf = Float(0.55 * frac * frac) * noise
            build[i] = level * (Float(kick) * 0.75 + 0.30 + hf) + Float(0.16 * frac) * Float(bass)
        }
        for i in 0..<buildN { build[i] = tanhf(build[i]) }
        append(build, name: "buildUp")

        // 20-30s: drop —— 全频段高能量爆发（比 build 末尾高约 6–8 dB）
        let dropLen = 10.0
        let dropN = Int(dropLen * sampleRate)
        var drop = [Float](repeating: 0, count: dropN)
        for i in 0..<dropN {
            let t = Double(i) / sampleRate
            let beatPhase = (t.truncatingRemainder(dividingBy: beatDur)) / beatDur
            let kick = exp(-beatPhase * 9.0)
            let bass = sin(2.0 * Double.pi * 58.0 * t)
            let lead = sin(2.0 * Double.pi * 660.0 * t) * 0.5 + sin(2.0 * Double.pi * 990.0 * t) * 0.35
            drop[i] = Float(0.85 * kick + 0.45) + Float(0.45 * bass) + Float(0.30 * lead)
        }
        for i in 0..<dropN { drop[i] = tanhf(drop[i] * 1.2) * 0.95 }
        append(drop, name: "drop")

        // 30-36s: break —— 低能量、只剩铺底
        let breakLen = 6.0
        let breakN = Int(breakLen * sampleRate)
        var brk = [Float](repeating: 0, count: breakN)
        for i in 0..<breakN {
            let t = Double(i) / sampleRate
            brk[i] = 0.06 * Float(sin(2.0 * Double.pi * 220.0 * t) + sin(2.0 * Double.pi * 277.18 * t))
        }
        append(brk, name: "break")

        // 36-40s: 静音
        append(silence(seconds: 4, sampleRate: sampleRate), name: "silence")

        return (samples, marks)
    }
}