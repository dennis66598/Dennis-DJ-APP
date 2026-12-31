import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("节拍与 BPM 跟踪")
struct BeatTrackerTests {

    let sr = 48000.0
    let hop = 512

    private func analyze(_ samples: [Float]) -> (SpectrumAnalyzer, BeatTracker, [AudioFeatures]) {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop)
        let bt = BeatTracker(sampleRate: sr, hopSize: hop)
        var all: [AudioFeatures] = []
        let chunk = Int(sr)
        var idx = 0
        while idx < samples.count {
            let end = min(idx + chunk, samples.count)
            let feats = sa.ingest(Array(samples[idx..<end]))
            for f in feats { bt.process(f) }
            all.append(contentsOf: feats)
            idx = end
        }
        return (sa, bt, all)
    }

    @Test("House/Tech House 常见 BPM 120–135 全部锁定且误差 ≤ 1 BPM")
    func bpmAcrossHouseTempos() {
        let tempos: [Double] = [120, 122, 124, 126, 128, 130, 132, 135]
        for bpm in tempos {
            let samples = SynthSignals.clickTrack(bpm: bpm, seconds: 14, sampleRate: sr)
            let (_, bt, _) = analyze(samples)
            let s = bt.state
            #expect(s.locked, "\(bpm) BPM 应锁定节拍")
            #expect(abs(s.bpm - bpm) <= 1.0, "\(bpm) BPM 识别偏差过大：\(s.bpm)")
            #expect(s.confidence > 0.4, "\(bpm) BPM 置信度过低：\(s.confidence)")
            print(String(format: "BPM %.0f → 识别 %.2f，置信度 %.2f，稳定=%@", bpm, s.bpm, s.confidence, s.isStable ? "是" : "否"))
        }
    }

    @Test("拍点事件计数接近理论值，相位在 0..1")
    func beatPhaseProgressionAndEvents() {
        let bpm = 128.0
        let samples = SynthSignals.clickTrack(bpm: bpm, seconds: 16, sampleRate: sr)
        let (_, bt, _) = analyze(samples)
        let s = bt.state
        #expect(s.locked)
        let beatPeriod = 60.0 / bpm
        let totalBeats = 16.0 / beatPeriod
        #expect(Double(s.beatCount) > totalBeats * 0.6, "拍点事件过少：\(s.beatCount) / \(totalBeats)")
        #expect(Double(s.beatCount) < totalBeats * 1.15)
        #expect(s.phase >= 0 && s.phase < 1)
    }

    @Test("静音 8 秒后自动解锁，置信度衰减")
    func silenceResetsLock() {
        let track = SynthSignals.clickTrack(bpm: 126, seconds: 10, sampleRate: sr) + SynthSignals.silence(seconds: 8, sampleRate: sr)
        let (_, bt, _) = analyze(track)
        #expect(bt.state.confidence < 0.1, "静音 8 秒后置信度应衰减解锁")
        #expect(!bt.state.locked)
    }

    @Test("Half-time / Double-time 候选")
    func halfAndDoubleCandidates() {
        let samples = SynthSignals.clickTrack(bpm: 130, seconds: 12, sampleRate: sr)
        let (_, bt, _) = analyze(samples)
        let s = bt.state
        #expect(abs(s.halfCandidate - s.bpm / 2) < 0.01)
        #expect(abs(s.doubleCandidate - s.bpm * 2) < 0.01)
    }

    @Test("无节奏白噪声不会得到高置信度锁定")
    func noiseStaysUncertain() {
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop)
        let bt = BeatTracker(sampleRate: sr, hopSize: hop)
        let noise = SynthSignals.noise(seconds: 12, sampleRate: sr, amplitude: 0.15, seed: 99)
        for f in sa.ingest(noise) { bt.process(f) }
        #expect(bt.state.confidence < 0.75, "白噪声不应产生极高置信度：\(bt.state.confidence)")
    }
}