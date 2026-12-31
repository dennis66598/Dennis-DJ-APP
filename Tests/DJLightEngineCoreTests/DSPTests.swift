import Testing
@testable import DJLightEngineCore

@Suite("DSP 频谱分析")
struct DSPTests {

    let sr = 48000.0

    @Test("频段能量隔离：45Hz 点亮 Sub，1kHz 点亮 Mid，8kHz 点亮 High")
    func bandEnergyIsolation() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65)

        let sub = sa.ingest(SynthSignals.sine(frequency: 45, seconds: 1.0, sampleRate: sr, amplitude: 0.5))
        let s = Array(sub.dropFirst(20))
        let avgSub = s.map { $0.sub }.reduce(0, +) / Float(s.count)
        let avgMid = s.map { $0.mid }.reduce(0, +) / Float(s.count)
        let avgHigh = s.map { $0.high }.reduce(0, +) / Float(s.count)
        #expect(avgSub > 0.6, "45Hz 正弦应点亮 Sub 频段")
        #expect(avgMid < 0.2, "45Hz 不应明显泄漏进 Mid")
        #expect(avgHigh < 0.1)

        let sa2 = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65)
        let mid = Array(sa2.ingest(SynthSignals.sine(frequency: 1000, seconds: 1.0, sampleRate: sr, amplitude: 0.4)).dropFirst(20))
        let avgMid2 = mid.map { $0.mid }.reduce(0, +) / Float(mid.count)
        let avgSub2 = mid.map { $0.sub }.reduce(0, +) / Float(mid.count)
        #expect(avgMid2 > 0.6)
        #expect(avgSub2 < 0.15)

        let sa3 = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65)
        let high = Array(sa3.ingest(SynthSignals.sine(frequency: 8000, seconds: 1.0, sampleRate: sr, amplitude: 0.3)).dropFirst(20))
        let avgHigh3 = high.map { $0.high }.reduce(0, +) / Float(high.count)
        #expect(avgHigh3 > 0.55)
    }

    @Test("RMS 与静音检测")
    func rmsAndSilence() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65, silenceThresholdDB: -45)
        let frames = sa.ingest(SynthSignals.sine(frequency: 440, seconds: 1.0, sampleRate: sr, amplitude: 0.5))
        let last = frames.last!
        // 0.5 幅度正弦 RMS ≈ 0.3536 → -9.03 dBFS
        #expect(abs(Double(last.rmsDB) + 9.03) < 1.0)
        #expect(!last.isSilent)

        let sa2 = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65, silenceThresholdDB: -45)
        let silent = sa2.ingest(SynthSignals.silence(seconds: 1.0, sampleRate: sr))
        let sLast = silent.last!
        #expect(sLast.isSilent)
        #expect(sLast.rmsDB < -80)
    }

    @Test("64-bin 频谱形状与时间轴步进")
    func spectrumShapeAndTimeAxis() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512)
        let frames = sa.ingest(SynthSignals.sine(frequency: 440, seconds: 0.5, sampleRate: sr, amplitude: 0.5))
        #expect(frames.last!.spectrum.count == 64)
        let expectedStep = 512.0 / sr
        if frames.count > 3 {
            let delta = frames[frames.count - 1].time - frames[frames.count - 2].time
            #expect(abs(delta - expectedStep) < 1e-6)
        }
        let spec = frames.last!.spectrum
        let peakIdx = spec.enumerated().max(by: { $0.element < $1.element })!.offset
        #expect((26...34).contains(peakIdx), "440Hz 的 64-bin 对数频谱峰应在中频区，实际 \(peakIdx)")
    }

    @Test("可调频段：修改 Mid 到 800–1200Hz 后 1kHz 被放大")
    func configurableBands() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65)
        var bands = BandConfig()
        bands.mid = BandRange(low: 800, high: 1200)
        sa.setBands(bands)
        let frames = Array(sa.ingest(SynthSignals.sine(frequency: 1000, seconds: 0.6, sampleRate: sr, amplitude: 0.4)).dropFirst(15))
        let avgMid = frames.map { $0.mid }.reduce(0, +) / Float(frames.count)
        #expect(avgMid > 0.7)
    }

    @Test("低电平白噪声不会把频段推高")
    func noiseDoesNotProduceStrongBands() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: 512, noiseFloorDB: -65)
        let frames = Array(sa.ingest(SynthSignals.noise(seconds: 1.0, sampleRate: sr, amplitude: 0.01)).dropFirst(20))
        let avg = frames.map { max($0.sub, max($0.bass, max($0.mid, $0.high))) }.reduce(0, +) / Float(frames.count)
        print("noise avg level:", avg, "rmsDB:", frames.last!.rmsDB, "sub:", frames.last!.sub, "bass:", frames.last!.bass, "mid:", frames.last!.mid, "high:", frames.last!.high)
        #expect(avg < 0.55)
    }
}