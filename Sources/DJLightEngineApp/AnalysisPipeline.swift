import Foundation
import DJLightEngineCore
import QuartzCore

/// 音频分析流水线：SpectrumAnalyzer → BeatTracker → SectionDetector。
/// `process` 在采集回调队列上调用；通过内部锁与渲染线程 / 主线程共享最新快照。
final class AnalysisPipeline {

    struct Snapshot {
        var features = AudioFeatures()
        var beat = BeatState()
        var section = SectionState()
        var lastBufferHostTime: CFTimeInterval = 0
        var lastLoudHostTime: CFTimeInterval = 0
        var buffersReceived: UInt64 = 0
        var framesProcessed: UInt64 = 0
        var lastProcessMs: Double = 0
    }

    private let lock = NSLock()
    private var analyzer: SpectrumAnalyzer
    private var beatTracker: BeatTracker
    private var sectionDetector: SectionDetector
    private var snap = Snapshot()
    private var sampleRate: Double
    private var config: AppConfig
    private let hopSize = 512
    private let fftSize = 2048

    init(sampleRate: Double = 48000, config: AppConfig = AppConfig()) {
        self.sampleRate = sampleRate
        self.config = config
        self.analyzer = SpectrumAnalyzer(
            sampleRate: sampleRate, fftSize: 2048, hopSize: 512,
            bands: config.bands, noiseFloorDB: config.noiseFloorDB,
            silenceThresholdDB: config.silenceThresholdDB
        )
        self.beatTracker = BeatTracker(sampleRate: sampleRate, hopSize: 512, config: config.beat)
        self.sectionDetector = SectionDetector(sampleRate: sampleRate, hopSize: 512, silenceThresholdDB: config.silenceThresholdDB)
    }

    /// 喂入单声道 PCM（采集回调线程）
    func process(samples: [Float], sampleRate sr: Double) {
        lock.lock()
        defer { lock.unlock() }

        if abs(sr - sampleRate) > 1.0 && sr > 8000 {
            rebuild(sampleRate: sr)
        }
        let t0 = CACurrentMediaTime()
        let feats = analyzer.ingest(samples)
        let t1 = CACurrentMediaTime()

        if !feats.isEmpty {
            for f in feats {
                let b = beatTracker.process(f)
                let s = sectionDetector.process(f, beat: b)
                snap.features = f
                snap.beat = b
                snap.section = s
            }
            snap.framesProcessed &+= UInt64(feats.count)
        }
        snap.buffersReceived &+= 1
        snap.lastBufferHostTime = t1
        if snap.features.rmsDB > config.silenceThresholdDB {
            snap.lastLoudHostTime = t1
        }
        snap.lastProcessMs = (t1 - t0) * 1000.0
    }

    private func rebuild(sampleRate sr: Double) {
        sampleRate = sr
        analyzer = SpectrumAnalyzer(
            sampleRate: sr, fftSize: fftSize, hopSize: hopSize,
            bands: config.bands, noiseFloorDB: config.noiseFloorDB,
            silenceThresholdDB: config.silenceThresholdDB
        )
        beatTracker = BeatTracker(sampleRate: sr, hopSize: hopSize, config: config.beat)
        sectionDetector = SectionDetector(sampleRate: sr, hopSize: hopSize, silenceThresholdDB: config.silenceThresholdDB)
        snap = Snapshot()
    }

    func applyConfig(_ c: AppConfig) {
        lock.lock()
        defer { lock.unlock() }
        config = c
        analyzer.setBands(c.bands)
        analyzer.setNoiseFloor(c.noiseFloorDB)
        analyzer.silenceThresholdDB = c.silenceThresholdDB
        beatTracker.config = c.beat
        sectionDetector.silenceThresholdDB = c.silenceThresholdDB
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        analyzer.reset()
        beatTracker.reset()
        sectionDetector.reset()
        snap = Snapshot()
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return snap
    }
}