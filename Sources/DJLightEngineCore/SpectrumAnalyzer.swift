import Foundation
import Accelerate

/// 本地实时频谱分析器：Hann 窗 + 2048 点 FFT（vDSP），可调频段、RMS、通量、频谱重心。
/// 非线程安全：所有 `ingest` 调用必须在同一个串行队列上。
public final class SpectrumAnalyzer {

    public let sampleRate: Double
    public let fftSize: Int
    public let hopSize: Int
    public var noiseFloorDB: Float
    public var silenceThresholdDB: Float

    public private(set) var bands: BandConfig
    public private(set) var analysisTime: Double = 0
    public private(set) var framesProduced: UInt64 = 0

    private let log2n: vDSP_Length
    private let halfN: Int
    private let fftSetup: FFTSetup

    private var window: [Float]
    private var windowed: [Float]
    private var realp: [Float]
    private var imagp: [Float]
    private var mags: [Float]
    private var magnitudes: [Float]
    private var prevMagnitudes: [Float]

    private var ring: [Float]
    private var ringWrite: Int = 0
    private var samplesSinceHop: Int = 0
    private var warmup: Int = 0

    // 频段 bin 区间
    private var subRange: Range<Int> = 0..<1
    private var bassRange: Range<Int> = 0..<1
    private var midRange: Range<Int> = 0..<1
    private var highRange: Range<Int> = 0..<1
    private var lowFluxMaxBin: Int = 1

    // 自适应归一化
    private var fluxEMA: Float = 0
    private var fluxSlowMax: Float = 0.02
    private var lowFluxEMA: Float = 0
    private var lowFluxSlowMax: Float = 0.02
    private var transientBaseline: Float = 0

    // UI 频谱分箱（64 个对数 bin → 起止索引）
    private var uiBinRanges: [Range<Int>] = []

    public init(
        sampleRate: Double,
        fftSize: Int = 2048,
        hopSize: Int = 512,
        bands: BandConfig = BandConfig(),
        noiseFloorDB: Float = -65,
        silenceThresholdDB: Float = -45
    ) {
        self.sampleRate = sampleRate
        self.fftSize = fftSize
        self.hopSize = hopSize
        self.bands = bands
        self.noiseFloorDB = noiseFloorDB
        self.silenceThresholdDB = silenceThresholdDB

        self.halfN = fftSize / 2
        self.log2n = vDSP_Length(log2(Double(fftSize)))
        self.fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!

        self.window = [Float](repeating: 0, count: fftSize)
        self.windowed = [Float](repeating: 0, count: fftSize)
        self.realp = [Float](repeating: 0, count: halfN)
        self.imagp = [Float](repeating: 0, count: halfN)
        self.mags = [Float](repeating: 0, count: halfN)
        self.magnitudes = [Float](repeating: 0, count: halfN)
        self.prevMagnitudes = [Float](repeating: 0, count: halfN)
        self.ring = [Float](repeating: 0, count: fftSize)

        // Hann 窗（周期型）
        for i in 0..<fftSize {
            window[i] = 0.5 - 0.5 * cos(2.0 * Float.pi * Float(i) / Float(fftSize))
        }

        recomputeBandRanges()
        recomputeUIBins()
    }

    deinit {
        if let setup = fftSetupOpt { vDSP_destroy_fftsetup(setup) }
    }

    private var fftSetupOpt: FFTSetup? { fftSetup }

    // MARK: - 配置

    public func setBands(_ newBands: BandConfig) {
        bands = newBands
        recomputeBandRanges()
    }

    public func setNoiseFloor(_ db: Float) {
        noiseFloorDB = min(max(db, -95), -25)
    }

    private func recomputeBandRanges() {
        let binHz = sampleRate / Double(fftSize)
        func range(_ r: BandRange) -> Range<Int> {
            let lo = max(1, Int(floor(Double(r.low) / binHz)))
            let hi = min(halfN - 1, Int(ceil(Double(r.high) / binHz)))
            let hiExclusive = max(lo + 1, hi + 1)
            return lo..<min(hiExclusive, halfN)
        }
        subRange = range(bands.sub)
        bassRange = range(bands.bass)
        midRange = range(bands.mid)
        highRange = range(bands.high)
        lowFluxMaxBin = min(halfN - 1, max(1, Int(300.0 / binHz)))
    }

    private func recomputeUIBins() {
        // 20Hz .. 20kHz 对数分布 64 bin
        let fMin = 20.0
        let fMax = min(20000.0, sampleRate / 2.0)
        let binHz = sampleRate / Double(fftSize)
        var ranges: [Range<Int>] = []
        for i in 0..<64 {
            let f0 = fMin * pow(fMax / fMin, Double(i) / 64.0)
            let f1 = fMin * pow(fMax / fMin, Double(i + 1) / 64.0)
            let b0 = max(1, Int(f0 / binHz))
            let b1 = min(halfN - 1, max(b0 + 1, Int(f1 / binHz)))
            ranges.append(b0..<b1)
        }
        uiBinRanges = ranges
    }

    // MARK: - 输入

    /// 喂入单声道 PCM 浮点采样（建议范围 -1..1）。返回本次产生的所有分析帧。
    public func ingest(_ samples: [Float]) -> [AudioFeatures] {
        var out: [AudioFeatures] = []
        out.reserveCapacity(samples.count / hopSize + 1)
        let n = samples.count
        var idx = 0
        while idx < n {
            let s = samples[idx]
            ring[ringWrite] = s
            ringWrite += 1
            if ringWrite >= fftSize { ringWrite = 0 }
            samplesSinceHop += 1
            warmup += 1
            idx += 1
            if samplesSinceHop >= hopSize {
                samplesSinceHop = 0
                if warmup >= fftSize {
                    out.append(analyze())
                }
            }
        }
        return out
    }

    /// 重置内部状态（重新连接音频时调用）
    public func reset() {
        for i in 0..<fftSize { ring[i] = 0 }
        ringWrite = 0
        samplesSinceHop = 0
        warmup = 0
        for i in 0..<halfN { prevMagnitudes[i] = 0; magnitudes[i] = 0 }
        fluxEMA = 0
        fluxSlowMax = 0.02
        lowFluxEMA = 0
        lowFluxSlowMax = 0.02
        transientBaseline = 0
    }

    // MARK: - 分析

    private func analyze() -> AudioFeatures {
        var f = AudioFeatures()
        analysisTime += Double(hopSize) / sampleRate
        f.time = analysisTime
        framesProduced &+= 1

        // 1) 取窗内数据：从 ringWrite 开始即最旧样本
        var sumSq: Float = 0
        var peak: Float = 0
        ring.withUnsafeBufferPointer { rp in
            window.withUnsafeBufferPointer { wp in
                windowed.withUnsafeMutableBufferPointer { op in
                    for i in 0..<fftSize {
                        let s = rp[(ringWrite + i) % fftSize]
                        sumSq += s * s
                        let a = abs(s)
                        if a > peak { peak = a }
                        op[i] = s * wp[i]
                    }
                }
            }
        }
        let rms = sqrt(sumSq / Float(fftSize))
        f.rms = rms
        f.rmsDB = 20 * log10(rms + 1e-7)
        f.peak = peak

        // 2) FFT
        realp.withUnsafeMutableBufferPointer { rp in
            imagp.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    let cp = UnsafeRawPointer(wp.baseAddress!).bindMemory(to: DSPComplex.self, capacity: halfN)
                    vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                mags.withUnsafeMutableBufferPointer { mp in
                    vDSP_zvmags(&split, 1, mp.baseAddress!, 1, vDSP_Length(halfN))
                }
            }
        }

        // 3) 幅度谱。zrip 输出为常规 DFT 的 2 倍，Hann 相干增益 0.5 → 系数 4/N。
        let scale = 4.0 / Float(fftSize)
        var totalMag: Float = 0
        var weighted: Float = 0
        for i in 0..<halfN {
            let m = sqrt(max(mags[i], 0)) * scale
            magnitudes[i] = m
            totalMag += m
            weighted += m * Float(i)
        }

        // 4) 频段能量
        func band(_ r: Range<Int>) -> (level: Float, db: Float) {
            var s: Float = 0
            for i in r { s += magnitudes[i] * magnitudes[i] }
            let amp = sqrt(s)
            let db = 20 * log10(amp + 1e-7)
            let lvl = min(max((db - noiseFloorDB) / (-noiseFloorDB), 0), 1)
            return (lvl, db)
        }
        let sub = band(subRange)
        let bass = band(bassRange)
        let mid = band(midRange)
        let high = band(highRange)
        f.sub = sub.level; f.subDB = sub.db
        f.bass = bass.level; f.bassDB = bass.db
        f.mid = mid.level; f.midDB = mid.db
        f.high = high.level; f.highDB = high.db

        // 5) 频谱通量（全频带 + 低频）
        var rawFlux: Float = 0
        var rawLowFlux: Float = 0
        for i in 1..<halfN {
            let d = magnitudes[i] - prevMagnitudes[i]
            if d > 0 {
                rawFlux += d
                if i <= lowFluxMaxBin { rawLowFlux += d }
            }
            prevMagnitudes[i] = magnitudes[i]
        }

        fluxEMA += 0.03 * (rawFlux - fluxEMA)
        if rawFlux > fluxSlowMax { fluxSlowMax = rawFlux } else { fluxSlowMax *= 0.9995 }
        if fluxSlowMax < 0.02 { fluxSlowMax = 0.02 }
        f.flux = min(max(rawFlux / fluxSlowMax, 0), 1)

        lowFluxEMA += 0.03 * (rawLowFlux - lowFluxEMA)
        if rawLowFlux > lowFluxSlowMax { lowFluxSlowMax = rawLowFlux } else { lowFluxSlowMax *= 0.9995 }
        if lowFluxSlowMax < 0.02 { lowFluxSlowMax = 0.02 }
        f.lowFlux = min(max(rawLowFlux / lowFluxSlowMax, 0), 1)

        // 瞬态：通量显著高于基线
        transientBaseline += 0.02 * (f.flux - transientBaseline)
        f.transient = min(max((f.flux - transientBaseline) / max(1 - transientBaseline, 0.05), 0), 1)

        // 6) 频谱重心
        f.centroid = totalMag > 1e-6 ? min(max((weighted / totalMag) / Float(halfN), 0), 1) : 0

        // 7) UI 频谱（64 bin，取峰值并转 dB 归一化）
        var spec = [Float](repeating: 0, count: 64)
        for (idx, r) in uiBinRanges.enumerated() {
            var m: Float = 0
            for i in r where magnitudes[i] > m { m = magnitudes[i] }
            let db = 20 * log10(m + 1e-6)
            spec[idx] = min(max((db - noiseFloorDB) / (-noiseFloorDB), 0), 1)
        }
        f.spectrum = spec

        // 8) 静音判定（分析层，基于 RMS 阈值，带一点滞回）
        let thresh = silenceThresholdDB
        if f.rmsDB < thresh - 3 {
            f.isSilent = true
        } else if f.rmsDB > thresh {
            f.isSilent = false
        } else {
            f.isSilent = rms < 1e-4
        }

        return f
    }
}