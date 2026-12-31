import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("段落识别与场景引擎")
struct SectionAndSceneTests {

    let sr = 48000.0
    let hop = 512

    private struct Timeline {
        var sections: [(time: Double, section: MusicSection)] = []
    }

    private func runStructured() -> (timeline: Timeline, marks: [(name: String, time: Double)]) {
        let (samples, marks) = SynthSignals.structuredTrack(sampleRate: sr)
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop, noiseFloorDB: -65, silenceThresholdDB: -45)
        let bt = BeatTracker(sampleRate: sr, hopSize: hop)
        let sd = SectionDetector(sampleRate: sr, hopSize: hop, silenceThresholdDB: -45)
        var tl = Timeline()
        let chunk = Int(sr)
        var idx = 0
        var lastSection: MusicSection = .idle
        while idx < samples.count {
            let end = min(idx + chunk, samples.count)
            for f in sa.ingest(Array(samples[idx..<end])) {
                _ = bt.process(f)
                let st = sd.process(f, beat: bt.state)
                if st.section != lastSection {
                    tl.sections.append((f.time, st.section))
                    lastSection = st.section
                }
            }
            idx = end
        }
        return (tl, marks)
    }

    @Test("结构轨：Groove → Build Up → Drop → Break → Idle 全部命中")
    func structuredTrackDetectsSections() {
        let (tl, marks) = runStructured()
        func mark(_ name: String) -> Double { marks.first(where: { $0.name == name })!.time }
        let grooveStart = mark("groove")
        let buildStart = mark("buildUp")
        let dropStart = mark("drop")
        let breakStart = mark("break")
        let silenceStart = mark("silence")

        print("段落时间线：", tl.sections.map { String(format: "%.1fs:%@", $0.time, $0.section.rawValue) }.joined(separator: " → "))

        func section(at t: Double) -> MusicSection {
            var current: MusicSection = .idle
            for item in tl.sections where item.time <= t { current = item.section }
            return current
        }

        #expect(section(at: grooveStart + 6) == .groove, "稳定 4/4 段应识别为 Groove")
        #expect(section(at: buildStart + 5) == .buildUp, "能量连续抬升段应识别为 Build Up")
        #expect(section(at: dropStart + 1.0) == .drop, "能量突增应触发 Drop")
        #expect(section(at: breakStart + 3.0) == .breakSection, "能量回落段应识别为 Break")
        #expect(section(at: silenceStart + 2.0) == .idle, "静音应回到 Idle")
    }

    @Test("Idle 待机：Ambient 低亮度、无高频闪烁")
    func idleStaysDimAndSmooth() {
        let engine = LightingSceneEngine(ledCount: 180)
        var feat = AudioFeatures()
        var section = SectionState()
        section.section = .idle
        let beat = BeatState()
        var maxV: Float = 0
        var t = 0.0
        for _ in 0..<180 {
            t += 1.0 / 60.0
            feat.time = t
            let frame = engine.render(RenderInput(time: t, dt: 1.0 / 60.0, features: feat, beat: beat, section: section))
            #expect(frame.count == 180)
            for c in frame {
                let v = max(c.r, max(c.g, c.b))
                maxV = max(maxV, v)
            }
        }
        #expect(engine.currentScene == .ambient)
        #expect(maxV < 0.12, "待机氛围亮度必须很低，实际 \(maxV)")

        var prev: [RGB] = []
        var maxDelta: Float = 0
        for _ in 0..<60 {
            t += 1.0 / 60.0
            feat.time = t
            let frame = engine.render(RenderInput(time: t, dt: 1.0 / 60.0, features: feat, beat: beat, section: section))
            if !prev.isEmpty {
                for i in 0..<frame.count {
                    let d = abs(frame[i].b - prev[i].b) + abs(frame[i].g - prev[i].g) + abs(frame[i].r - prev[i].r)
                    maxDelta = max(maxDelta, d)
                }
            }
            prev = frame
        }
        #expect(maxDelta < 0.03, "Ambient 不应出现高频闪烁，最大帧间差 \(maxDelta)")
    }

    @Test("Drop 场景进入瞬间明显更亮")
    func dropSceneIsBright() {
        let engine = LightingSceneEngine(ledCount: 300)
        var feat = AudioFeatures()
        feat.bass = 1; feat.sub = 1; feat.mid = 0.6; feat.high = 0.6
        var beat = BeatState()
        beat.bpm = 128; beat.locked = true; beat.confidence = 0.9; beat.phase = 0.05
        var section = SectionState()
        section.section = .drop
        section.dropPulse = 1.0
        section.intensity = 1
        var t = 0.0
        var frame: [RGB] = []
        for _ in 0..<20 {
            t += 1.0 / 60.0
            feat.time = t
            beat.phase = (t * 128.0 / 60.0).truncatingRemainder(dividingBy: 1)
            frame = engine.render(RenderInput(time: t, dt: 1.0 / 60.0, features: feat, beat: beat, section: section))
        }
        #expect(engine.currentScene == .drop)
        let peak = frame.map { max($0.r, max($0.g, $0.b)) }.max() ?? 0
        #expect(peak > 0.6, "Drop 进入瞬间应有明显爆发亮度，实际 \(peak)")
    }

    @Test("场景切换为融合过渡而非瞬变，Break 低亮度")
    func sceneSwitchingIsBlended() {
        let engine = LightingSceneEngine(ledCount: 60)
        var feat = AudioFeatures()
        var beat = BeatState()
        var groove = SectionState(); groove.section = .groove; groove.intensity = 0.8
        feat.bass = 0.8; beat.bpm = 126; beat.locked = true; beat.confidence = 0.9
        var t = 0.0
        var last: [RGB] = []
        for _ in 0..<30 {
            t += 1.0 / 60; feat.time = t
            last = engine.render(RenderInput(time: t, dt: 1.0 / 60, features: feat, beat: beat, section: groove))
        }
        #expect(engine.currentScene == .groove)

        var brk = SectionState(); brk.section = .breakSection
        t += 1.0 / 60; feat.time = t
        let first = engine.render(RenderInput(time: t, dt: 1.0 / 60, features: feat, beat: beat, section: brk))
        #expect(engine.currentScene == .breakSection)
        var delta: Float = 0
        for i in 0..<first.count { delta += abs(first[i].b - last[i].b) }
        delta /= Float(first.count)
        #expect(delta < 0.28, "场景切换首帧应处于融合过渡中，实际差 \(delta)")

        for _ in 0..<110 {
            t += 1.0 / 60; feat.time = t
            _ = engine.render(RenderInput(time: t, dt: 1.0 / 60, features: feat, beat: beat, section: brk))
        }
        let settled = engine.render(RenderInput(time: t, dt: 1.0 / 60, features: feat, beat: beat, section: brk))
        let maxV = settled.map { max($0.r, max($0.g, $0.b)) }.max() ?? 0
        #expect(maxV < 0.35, "Break 应为低亮度，实际 \(maxV)")
    }

    @Test("灯珠数量可动态修改")
    func resizeKeepsFrameSize() {
        let engine = LightingSceneEngine(ledCount: 300)
        engine.resize(ledCount: 180)
        var feat = AudioFeatures(); feat.time = 1
        let frame = engine.render(RenderInput(time: 1, dt: 1.0 / 60, features: feat, beat: BeatState(), section: SectionState()))
        #expect(frame.count == 180)
    }
}