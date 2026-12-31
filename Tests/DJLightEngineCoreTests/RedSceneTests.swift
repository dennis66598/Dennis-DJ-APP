import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("RED PSYCHEDELIC 调色板与场景引擎")
struct RedSceneTests {

    // MARK: - 辅助

    static let dt = 1.0 / 30.0

    /// 可编程输入驱动器：按 30 FPS 节拍生成 RenderInput。
    final class Driver {
        let engine: RedSceneEngine
        var t: Double = 0
        var bpm: Double = 126
        var beatOverride: Double? = nil

        init(ledCount: Int = 180, settings: RedEngineSettings = RedEngineSettings()) {
            engine = RedSceneEngine(ledCount: ledCount, settings: settings)
        }

        @discardableResult
        func step(
            section: MusicSection = .groove,
            intensity: Float = 0.70,
            rmsDB: Float = -16,
            bass: Float = 0.75,
            mid: Float = 0.5,
            high: Float = 0.35,
            silent: Bool = false,
            locked: Bool = true,
            lowFlux: Float = 0.2
        ) -> [RGB] {
            t += RedSceneTests.dt
            let beats = t * bpm / 60.0
            var f = AudioFeatures()
            f.time = t
            f.rmsDB = silent ? -85 : rmsDB
            f.rms = powf(10, f.rmsDB / 20)
            f.bass = silent ? 0 : bass
            f.sub = silent ? 0 : bass * 0.8
            f.mid = silent ? 0 : mid
            f.high = silent ? 0 : high
            f.lowFlux = silent ? 0 : lowFlux
            f.transient = silent ? 0 : 0.25
            f.isSilent = silent
            f.spectrum = [Float](repeating: silent ? 0 : 0.4, count: 64)
            var beat = BeatState()
            beat.bpm = locked ? bpm : 0
            beat.locked = locked
            beat.confidence = locked ? 0.9 : 0
            beat.phase = beatOverride ?? beats.truncatingRemainder(dividingBy: 1)
            beat.beatCount = Int(beats)
            beat.timeSinceLastBeat = beat.phase * 60.0 / bpm
            var s = SectionState()
            s.section = silent ? .idle : section
            s.intensity = silent ? 0 : intensity
            return engine.render(RenderInput(time: t, dt: Float(RedSceneTests.dt), features: f, beat: beat, section: s))
        }

        @discardableResult
        func run(_ seconds: Double, _ body: () -> [RGB]) -> [[RGB]] {
            let frames = max(1, Int((seconds / RedSceneTests.dt).rounded()))
            var out: [[RGB]] = []
            out.reserveCapacity(frames)
            for _ in 0..<frames { out.append(body()) }
            return out
        }
    }

    private func maxV(_ f: [RGB]) -> Float {
        var m: Float = 0
        for c in f { m = max(m, max(c.r, max(c.g, c.b))) }
        return m
    }

    private func meanV(_ f: [RGB]) -> Float {
        guard !f.isEmpty else { return 0 }
        var s: Float = 0
        for c in f { s += max(c.r, max(c.g, c.b)) }
        return s / Float(f.count)
    }

    private func maxPixelDelta(_ a: [RGB], _ b: [RGB]) -> Float {
        var m: Float = 0
        let n = min(a.count, b.count)
        for i in 0..<n {
            m = max(m, max(abs(a[i].r - b[i].r), max(abs(a[i].g - b[i].g), abs(a[i].b - b[i].b))))
        }
        return m
    }

    private func meanAbsDelta(_ a: [RGB], _ b: [RGB]) -> Float {
        var s: Float = 0
        let n = min(a.count, b.count)
        for i in 0..<n {
            s += abs(a[i].r - b[i].r) + abs(a[i].g - b[i].g) + abs(a[i].b - b[i].b)
        }
        return s / Float(max(n, 1)) / 3
    }

    private func peakIndex(_ f: [RGB]) -> Int {
        var best = 0
        var bv: Float = -1
        for (i, c) in f.enumerated() {
            let v = max(c.r, max(c.g, c.b))
            if v > bv { bv = v; best = i }
        }
        return best
    }

    /// 统计亮度超过阈值的连通簇数量（环形）
    private func clusterCount(_ f: [RGB], threshold: Float) -> Int {
        let n = f.count
        let hot = f.map { max($0.r, max($0.g, $0.b)) > threshold }
        if hot.allSatisfy({ $0 }) { return 1 }
        var count = 0
        for i in 0..<n where hot[i] && !hot[(i - 1 + n) % n] { count += 1 }
        return max(count, hot.contains(true) ? 1 : 0)
    }

    /// 帧间整体平移量（像素）：-maxShift...maxShift
    private func bestShift(_ a: [RGB], _ b: [RGB], maxShift: Int) -> Int {
        let n = a.count
        let va = a.map { max($0.r, max($0.g, $0.b)) }
        let vb = b.map { max($0.r, max($0.g, $0.b)) }
        var bestS = 0
        var bestScore: Float = -1
        for s in -maxShift...maxShift {
            var score: Float = 0
            for i in 0..<n {
                let j = ((i + s) % n + n) % n
                score += va[i] * vb[j]
            }
            if score > bestScore { bestScore = score; bestS = s }
        }
        return bestS
    }

    // MARK: - 调色板

    @Test("调色板：8 个预设色与规范一致")
    func palettePresetsMatchSpec() {
        let expect: [(RedPalettePreset, UInt32, String)] = [
            (.deepBloodRed, 0x470009, "#470009"),
            (.darkCrimson, 0x780014, "#780014"),
            (.scarletRed, 0xC60025, "#C60025"),
            (.hotRed, 0xFF1737, "#FF1737"),
            (.lavaOrange, 0xFF562B, "#FF562B"),
            (.darkMagenta, 0x8E174E, "#8E174E"),
            (.neonPink, 0xFF277D, "#FF277D"),
            (.warmWhite, 0xF4DADA, "#F4DADA"),
        ]
        #expect(RedPalettePreset.allCases.count == 8)
        for (p, hex, str) in expect {
            #expect(p.hex == hex)
            #expect(p.hexString == str)
            #expect(p.rgb == RGB(hex: hex))
        }
    }

    @Test("调色板：权重归一化、全零回退默认、方向映射")
    func paletteNormalization() {
        let s = RedPaletteSettings()
        let stops = RedPalette.stops(s)
        #expect(stops.count == 8)
        let total = stops.reduce(0) { $0 + $1.weight }
        #expect(abs(total - 1) < 1e-4)
        for i in 1..<stops.count {
            #expect(stops[i].center > stops[i - 1].center)
        }
        #expect(stops.last!.center < 1)

        // 全 0 → 回退默认比例
        var zero = RedPaletteSettings()
        for p in RedPalettePreset.allCases { zero.setWeight(0, for: p) }
        #expect(RedPalette.stops(zero).count == 8)

        // 只保留两个颜色 → 只在这两个颜色之间插值
        var two = RedPaletteSettings()
        for p in RedPalettePreset.allCases { two.setWeight(0, for: p) }
        two.setWeight(50, for: .deepBloodRed)
        two.setWeight(50, for: .hotRed)
        let twoStops = RedPalette.stops(two)
        #expect(twoStops.count == 2)
        let mid = RedPalette.color(at: 0.5, stops: twoStops, saturation: 1)
        let expectMid = RGB.lerp(RedPalettePreset.deepBloodRed.rgb, RedPalettePreset.hotRed.rgb, 0.5)
        #expect(abs(mid.r - expectMid.r) < 0.02 && abs(mid.b - expectMid.b) < 0.02)

        // 镜像：0.2 与 0.8 相同；正反向互为补
        let m1 = RedPalette.mapPosition(0.2, direction: .mirrored)
        let m2 = RedPalette.mapPosition(0.8, direction: .mirrored)
        #expect(abs(m1 - m2) < 1e-5)
        #expect(abs(RedPalette.mapPosition(0.3, direction: .reverse)
                    - RedPalette.mapPosition(0.7, direction: .forward)) < 1e-5)
    }

    @Test("调色板：默认比例下所有采样点红色主导，饱和度 0 退化为灰度")
    func paletteRedDominant() {
        let s = RedPaletteSettings()
        let stops = RedPalette.stops(s)
        for i in 0..<64 {
            let c = RedPalette.color(at: Float(i) / 64.0, stops: stops, saturation: 1)
            #expect(c.r >= c.g && c.r >= c.b, "位置 \(i)/64 颜色不满足红色主导: \(c)")
        }
        let gray = RedPalette.color(at: 0.2, stops: stops, saturation: 0)
        #expect(abs(gray.r - gray.g) < 1e-3 && abs(gray.g - gray.b) < 1e-3)
        // 高饱和 → 与低饱和有差异
        let hi = RedPalette.color(at: 0.3, stops: stops, saturation: 1.4)
        let lo = RedPalette.color(at: 0.3, stops: stops, saturation: 0.4)
        #expect(lo.g > hi.g - 0.001 || lo.b > hi.b - 0.001)
    }

    @Test("调色板：参数 sanitized 限制范围")
    func paletteSanitized() {
        var s = RedPaletteSettings()
        s.deepBloodRed = 999
        s.hotRed = -5
        s.saturation = 9
        let c = s.sanitized()
        #expect(c.deepBloodRed == 100)
        #expect(c.hotRed == 0)
        #expect(c.saturation == 1.5)
    }

    // MARK: - 待机 / BLOOD FLOW

    @Test("无音乐：默认进入 BLOOD FLOW 待机，流动且低亮度、平滑无闪烁")
    func standbyBloodFlow() {
        let d = Driver(ledCount: 180)
        let warm = d.run(2.0) { d.step(silent: true) }
        #expect(d.engine.activeScene == .bloodFlow)
        #expect(d.engine.isStandbyActive == true)

        let stats = warm
        let peaks = stats.map { maxV($0) }
        let means = stats.map { meanV($0) }
        #expect(means.allSatisfy { $0 > 0.02 && $0 < 0.45 }, "待机平均亮度应在低区间，min \(means.min()!) max \(means.max()!)")
        #expect(peaks.max()! < 0.80, "待机不应出现高亮直冲，峰值 \(peaks.max()!)")

        // 帧间平滑（无高频闪烁）
        var maxDelta: Float = 0
        for i in 1..<warm.count {
            maxDelta = max(maxDelta, maxPixelDelta(warm[i - 1], warm[i]))
        }
        #expect(maxDelta < 0.09, "BLOOD FLOW 帧间最大跳变 \(maxDelta)")

        // 1 秒后仍在流动：能量波向前推进
        var prev = warm.last!
        var forwardSteps = 0
        for _ in 0..<3 {
            let frames = d.run(1.0) { d.step(silent: true) }
            var moved: Float = 0
            for i in 1..<frames.count { moved = max(moved, meanAbsDelta(frames[i - 1], frames[i])) }
            let s = bestShift(prev, frames.last!, maxShift: 16)
            if s >= 1 { forwardSteps += 1 }
            #expect(meanAbsDelta(prev, frames.last!) > 0.004, "1 秒内画面应持续变化")
            prev = frames.last!
            _ = moved
        }
        #expect(forwardSteps >= 2, "能量波应沿灯带向前推进（3 次采样中 \(forwardSteps) 次正向）")

        // 不是整条灯带始终同一亮度：存在空间差异
        let f = warm.last!
        let vals = f.map { max($0.r, max($0.g, $0.b)) }
        let mn = vals.min()!, mx = vals.max()!
        #expect(mx - mn > 0.03, "整条灯带不应完全均匀，实际 \(mn)..\(mx)")
        #expect(mn > 0.0, "不允许完全熄灭")
    }

    @Test("三种待机风格：DARK AMBIENT / RED BREATHING 低亮平滑")
    func standbyStyles() {
        // DARK AMBIENT
        var stA = RedEngineSettings()
        stA.standby = .darkAmbient
        let dA = Driver(ledCount: 120, settings: stA)
        let framesA = dA.run(4.2) { dA.step(silent: true) }
        #expect(dA.engine.activeScene == .darkAmbient)
        #expect(dA.engine.isStandbyActive)
        #expect(framesA.map { maxV($0) }.max()! < 0.12)
        var maxDeltaA: Float = 0
        for i in 1..<framesA.count { maxDeltaA = max(maxDeltaA, maxPixelDelta(framesA[i - 1], framesA[i])) }
        #expect(maxDeltaA < 0.02)

        // RED BREATHING
        var stB = RedEngineSettings()
        stB.standby = .redBreathing
        let dB = Driver(ledCount: 120, settings: stB)
        let framesB = dB.run(4.2) { dB.step(silent: true) }
        #expect(dB.engine.activeScene == .redBreathing)
        var means: [Float] = []
        var last: [RGB] = framesB.last!
        for _ in 0..<8 {
            let fr = dB.run(1.0) { dB.step(silent: true) }
            means.append(meanV(fr.last!))
            last = fr.last!
        }
        _ = last
        #expect(means.max()! - means.min()! > 0.05, "RED BREATHING 应有明显呼吸起伏，range \(means.min()!)..\(means.max()!)")
        #expect(means.max()! < 0.4)

        // 手动切回默认待机风格：BLOOD FLOW
        stA.standby = .bloodFlow
        dA.engine.settings = stA
        let fr = dA.run(2.5) { dA.step(silent: true) }
        #expect(dA.engine.activeScene == .bloodFlow)
        #expect(fr.last!.contains(where: { max($0.r, max($0.g, $0.b)) > 0.02 }))
    }

    @Test("静音判定：短暂停顿不进待机，超过静音时间才进入待机；音乐恢复自动退出")
    func standbySettleAndResume() {
        let d = Driver(ledCount: 120)
        // 静音 5 秒 → 进入待机
        d.run(5.0) { d.step(silent: true) }
        #expect(d.engine.isStandbyActive)
        #expect(d.engine.activeScene == .bloodFlow)

        // 音乐恢复 → 0.7s 内切回音乐场景
        d.run(0.7) { d.step(section: .groove, intensity: 0.6, rmsDB: -16) }
        #expect(!d.engine.isStandbyActive)
        #expect(d.engine.activeScene == .redPulse || d.engine.activeScene == .fireChaser, "恢复音乐后应立即离开待机，实际 \(d.engine.activeScene)")

        // 稳定 6 秒（保证能量斜率归零、无 inferno）
        d.run(6.0) { d.step(section: .groove, intensity: 0.6, rmsDB: -16) }
        #expect(d.engine.activeScene == .redPulse, "稳定 Groove 应为 RED PULSE，实际 \(d.engine.activeScene)")

        // 短暂静音 2 秒（< 3.5s settle）→ 不进入待机
        d.run(2.0) { d.step(silent: true) }
        #expect(!d.engine.isStandbyActive, "2 秒停顿不应进入待机")
        #expect(d.engine.activeScene != .darkAmbient && d.engine.activeScene != .redBreathing)

        // 继续静音到超过 3.5 秒 → 进入待机 BLOOD FLOW
        d.run(2.2) { d.step(silent: true) }
        #expect(d.engine.isStandbyActive)
        #expect(d.engine.activeScene == .bloodFlow)

        // 再恢复 → 再次离开待机
        d.run(0.7) { d.step(section: .groove, intensity: 0.6, rmsDB: -16) }
        #expect(!d.engine.isStandbyActive)
    }

    // MARK: - 各模式算法性质

    @Test("RED PULSE：Kick 触发亮度脉冲，低频越强脉冲越明显，非整条同步死闪")
    func redPulseFollowsKick() {
        func runEngine(bass: Float) -> (kick: Float, mid: Float, engine: RedSceneEngine, frames: [[RGB]]) {
            let d = Driver(ledCount: 120)
            d.run(8.0) { d.step(section: .groove, intensity: 0.60, rmsDB: -16, bass: bass) }
            #expect(d.engine.activeScene == .redPulse, "稳定 Groove 应为 RED PULSE，实际 \(d.engine.activeScene)")
            var kickV: [Float] = []; var midV: [Float] = []
            var frames: [[RGB]] = []
            for _ in 0..<120 {
                let f = d.step(section: .groove, intensity: 0.60, rmsDB: -16, bass: bass)
                frames.append(f)
                let phase = (d.t * d.bpm / 60.0).truncatingRemainder(dividingBy: 1)
                let v = meanV(f)
                if phase < 0.12 { kickV.append(v) } else if phase > 0.42 && phase < 0.60 { midV.append(v) }
            }
            let k = kickV.reduce(0, +) / Float(max(kickV.count, 1))
            let m = midV.reduce(0, +) / Float(max(midV.count, 1))
            return (k, m, d.engine, frames)
        }

        let strong = runEngine(bass: 0.95)
        let weak = runEngine(bass: 0.25)
        #expect(strong.kick > strong.mid * 1.25, "Kick 帧应明显亮于拍间：kick \(strong.kick) vs mid \(strong.mid)")
        #expect(strong.kick > weak.kick * 1.10, "低频更强时脉冲应更明显：强 \(strong.kick) vs 弱 \(weak.kick)")

        // 不是整条灯带机械同步：同一帧内存在空间梯度
        let f = strong.frames.first!
        let center = maxV([f[f.count / 2]])
        let edge = maxV([f[2]])
        #expect(center > edge * 1.15 || edge > center * 0.5, "脉冲应有中心→两端的空间结构")

        // 全帧亮度在合理范围
        #expect(strong.frames.map { maxV($0) }.max()! <= 0.92)
        #expect(strong.frames.map { meanV($0) }.max()! < 0.75)
    }

    @Test("ACID TRANCE：Break 段落自动进入，多相位流动且不杂乱")
    func acidTranceFlows() {
        let d = Driver(ledCount: 180)
        d.run(2.0) { d.step(section: .groove, intensity: 0.6, rmsDB: -16) }
        d.run(3.0) { d.step(section: .breakSection, intensity: 0.45, rmsDB: -26, bass: 0.3, high: 0.2) }
        #expect(d.engine.activeScene == .acidTrance, "Break 段落应进入 ACID TRANCE，实际 \(d.engine.activeScene)")
        // 取融合完成后的稳定段统计
        let frames = d.run(1.5) { d.step(section: .breakSection, intensity: 0.45, rmsDB: -26, bass: 0.3, high: 0.2) }
        let f = frames.last!
        let vals = f.map { max($0.r, max($0.g, $0.b)) }
        let mean = vals.reduce(0, +) / Float(vals.count)
        var variance: Float = 0
        for v in vals { variance += (v - mean) * (v - mean) }
        variance /= Float(vals.count)
        #expect(sqrt(variance) > 0.015, "ACID TRANCE 应有明显空间亮度起伏，std \(sqrt(variance))")
        #expect(mean > 0.04 && mean < 0.65, "平均亮度区间合理，实际 \(mean)")
        #expect(vals.max()! <= 0.92)

        // 0.5 秒后画面明显不同（流动）
        let later = d.run(0.5) { d.step(section: .breakSection, intensity: 0.45, rmsDB: -26, bass: 0.3, high: 0.2) }.last!
        #expect(meanAbsDelta(f, later) > 0.02, "ACID TRANCE 应持续流动")
        // 相邻帧平滑（不杂乱随机闪）
        var maxD: Float = 0
        for i in 1..<frames.count { maxD = max(maxD, maxPixelDelta(frames[i - 1], frames[i])) }
        #expect(maxD < 0.25, "ACID TRANCE 帧间不应突变，实际 \(maxD)")

        // 包含紫红深度（至少存在偏紫的像素：B > G 且 R > G）
        let purplePixels = later.filter { $0.r > $0.g + 0.05 && $0.b > $0.g + 0.02 }
        #expect(!purplePixels.isEmpty, "ACID TRANCE 应有紫红成分")
    }

    @Test("FIRE CHASER：Build Up 进入，正向/反向追逐，能量越高光点越多")
    func fireChaserChase() {
        func makeEngine(dir: ChaseDirection) -> Driver {
            var st = RedEngineSettings()
            st.mode = .manual
            st.manualScene = .fireChaser
            st.chaseDirection = dir
            return Driver(ledCount: 180, settings: st)
        }

        // 正向：单个光点（低能量）沿 +x 移动
        let dF = makeEngine(dir: .forward)
        dF.run(1.0) { dF.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05) }
        #expect(dF.engine.activeScene == .fireChaser)
        var prevIdx = peakIndex(dF.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05))
        var total: Int = 0
        for _ in 0..<60 {
            let f = dF.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05)
            let idx = peakIndex(f)
            var delta = idx - prevIdx
            if delta < -90 { delta += 180 }
            if delta > 90 { delta -= 180 }
            total += delta
            prevIdx = idx
        }
        #expect(total > 40, "正向追逐应沿 +x 移动，2 秒净位移 \(total) px")

        // 反向：沿 -x 移动
        let dR = makeEngine(dir: .reverse)
        dR.run(1.0) { dR.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05) }
        var prevIdxR = peakIndex(dR.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05))
        var totalR: Int = 0
        for _ in 0..<60 {
            let f = dR.step(section: .groove, intensity: 0.3, rmsDB: -34, bass: 0.1, high: 0.1, lowFlux: 0.05)
            let idx = peakIndex(f)
            var delta = idx - prevIdxR
            if delta < -90 { delta += 180 }
            if delta > 90 { delta -= 180 }
            totalR += delta
            prevIdxR = idx
        }
        #expect(totalR < -40, "反向追逐应沿 -x 移动，2 秒净位移 \(totalR) px")

        // 能量越高光点越多：低能量 1 簇，高能量 ≥ 2 簇
        let dLow = makeEngine(dir: .forward)
        dLow.run(1.5) { dLow.step(section: .groove, intensity: 0.3, rmsDB: -38, bass: 0.1, high: 0.1, lowFlux: 0.05) }
        let lowFrame = dLow.step(section: .groove, intensity: 0.3, rmsDB: -38, bass: 0.1, high: 0.1, lowFlux: 0.05)
        let lowClusters = clusterCount(lowFrame, threshold: 0.25)
        let dH = makeEngine(dir: .forward)
        dH.run(1.5) { dH.step(section: .groove, intensity: 0.9, rmsDB: -12, bass: 0.95, high: 0.6, lowFlux: 0.8) }
        let highFrame = dH.step(section: .groove, intensity: 0.9, rmsDB: -12, bass: 0.95, high: 0.6, lowFlux: 0.8)
        let highClusters = clusterCount(highFrame, threshold: 0.25)
        #expect(lowClusters == 1, "低能量应只有 1 个光点，实际 \(lowClusters)")
        #expect(highClusters >= 2, "高能量应增加追逐光点数量，实际 \(highClusters)")

        // 双向：正向 + 反向同时存在（至少出现两个分离簇）
        let dB = makeEngine(dir: .both)
        dB.run(1.5) { dB.step(section: .groove, intensity: 0.9, rmsDB: -12, bass: 0.95, high: 0.6, lowFlux: 0.8) }
        let bothFrame = dB.step(section: .groove, intensity: 0.9, rmsDB: -12, bass: 0.95, high: 0.6, lowFlux: 0.8)
        #expect(clusterCount(bothFrame, threshold: 0.25) >= 2)

        // 自动映射：Build Up → FIRE CHASER
        let dA = Driver(ledCount: 120)
        dA.run(2.0) { dA.step(section: .groove, intensity: 0.5, rmsDB: -20) }
        dA.run(1.5) { dA.step(section: .buildUp, intensity: 0.75, rmsDB: -15, bass: 0.9, high: 0.7) }
        #expect(dA.engine.activeScene == .fireChaser, "Build Up 应映射到 FIRE CHASER，实际 \(dA.engine.activeScene)")
    }

    @Test("RED DROP：Drop 触发爆发 + 白热强调；退出后冷却期内不重复触发；冷却结束可再次触发")
    func redDropBurstAndCooldown() {
        let d = Driver(ledCount: 180)
        d.run(8.0) { d.step(section: .groove, intensity: 0.60, rmsDB: -16) }
        #expect(d.engine.activeScene == .redPulse)
        let preMean = meanV(d.step(section: .groove, intensity: 0.60, rmsDB: -16))

        // 进入 Drop
        let burstFrames = d.run(0.30) { d.step(section: .drop, intensity: 0.95, rmsDB: -12) }
        #expect(d.engine.activeScene == .redDrop)
        #expect(d.engine.dropTriggerCount == 1)
        #expect(d.engine.accentFireCount == 1)
        #expect(d.engine.strobeLimitedEvents == 0)
        let burstMean = burstFrames.map { meanV($0) }.max()!
        let burstPeak = burstFrames.map { maxV($0) }.max()!
        #expect(burstMean > preMean * 1.25, "Drop 爆发应明显更亮：burst \(burstMean) vs pre \(preMean)")
        #expect(burstPeak > 0.65, "Drop 峰值亮度 \(burstPeak)")
        #expect(burstFrames.map { maxV($0) }.max()! <= 0.92)

        // 高潮结束回落 Groove
        let settle = d.run(2.0) { d.step(section: .groove, intensity: 0.60, rmsDB: -16) }
        #expect(d.engine.activeScene != .redDrop, "Drop 结束应离开 RED DROP，实际 \(d.engine.activeScene)")
        _ = settle

        // 冷却期内（离开后 ~2.5s）再次 Drop → 不应重新触发
        d.run(0.3) { d.step(section: .groove, intensity: 0.60, rmsDB: -16) }
        d.run(1.0) { d.step(section: .drop, intensity: 0.95, rmsDB: -12) }
        #expect(d.engine.activeScene != .redDrop, "冷却期内不应重复触发 RED DROP")
        #expect(d.engine.dropTriggerCount == 1)

        // 冷却期结束（离开后累计 > 6s）再 Drop → 重新触发
        d.run(4.0) { d.step(section: .groove, intensity: 0.60, rmsDB: -16) }
        d.run(0.5) { d.step(section: .drop, intensity: 0.95, rmsDB: -12) }
        #expect(d.engine.activeScene == .redDrop)
        #expect(d.engine.dropTriggerCount == 2)
        #expect(d.engine.accentFireCount == 2)
        #expect(d.engine.transitionCount >= 4)
    }

    @Test("INFERNO：持续高能 5 秒进入，掉能量退出，滞回防止抖动；不会全部灯珠顶满")
    func infernoHysteresisAndDynamics() {
        let d = Driver(ledCount: 180)
        // 1.2 秒高能还不够
        d.run(3.0) { d.step(section: .groove, intensity: 0.95, rmsDB: -12, bass: 0.9, high: 0.6) }
        #expect(d.engine.activeScene != .inferno, "高能不足 5 秒不应进入 INFERNO，实际 \(d.engine.activeScene)")
        // 继续到 6 秒
        let burn = d.run(3.5) { d.step(section: .groove, intensity: 0.95, rmsDB: -12, bass: 0.9, high: 0.6) }
        #expect(d.engine.activeScene == .inferno, "持续高能应进入 INFERNO，实际 \(d.engine.activeScene)")
        let frames = Array(burn.suffix(45))
        let means = frames.map { meanV($0) }
        let peaks = frames.map { maxV($0) }
        #expect(means.max()! < 0.70, "INFERNO 平均亮度不应顶满，实际 \(means.max()!)")
        #expect(peaks.max()! <= 0.921, "亮度封顶 ≤ 0.92，实际 \(peaks.max()!)")
        for f in frames {
            let hot = f.filter { max($0.r, max($0.g, $0.b)) > 0.88 }.count
            #expect(hot < f.count / 2, "不允许所有灯珠持续处于最高亮度（\(hot)/\(f.count)）")
        }
        // 有空间层次（亮度起伏）
        let vals = frames.last!.map { max($0.r, max($0.g, $0.b)) }
        #expect(vals.max()! - vals.min()! > 0.15)

        // 能量下降 2.5s+ → 退出
        d.run(3.0) { d.step(section: .groove, intensity: 0.45, rmsDB: -24, bass: 0.4, high: 0.3) }
        #expect(d.engine.activeScene != .inferno, "能量下降应退出 INFERNO，实际 \(d.engine.activeScene)")

        // 再次高能 3 秒（<5s）→ 不进入
        d.run(3.0) { d.step(section: .groove, intensity: 0.95, rmsDB: -12, bass: 0.9, high: 0.6) }
        #expect(d.engine.activeScene != .inferno, "退出后需重新累计 5 秒")
        // 再 2.5 秒 → 重新进入
        d.run(2.5) { d.step(section: .groove, intensity: 0.95, rmsDB: -12, bass: 0.9, high: 0.6) }
        #expect(d.engine.activeScene == .inferno)
    }

    // MARK: - 切换 / 参数 / 保护

    @Test("手动模式：直接切场景；交叉融合平滑；平滑度参数控制融合时长")
    func manualSwitchAndBlending() {
        var st = RedEngineSettings()
        st.mode = .manual
        st.manualScene = .fireChaser
        st.transitionSmoothness = 1.0
        let d = Driver(ledCount: 120, settings: st)
        let warm = d.run(1.5) { d.step(section: .groove, intensity: 0.7) }
        #expect(d.engine.activeScene == .fireChaser)
        #expect(!d.engine.isStandbyActive)

        let before = warm.last!
        d.engine.settings.manualScene = .darkAmbient
        let first = d.step(section: .groove, intensity: 0.7)
        #expect(d.engine.activeScene == .darkAmbient)
        #expect(d.engine.lastBlendDuration > 1.0, "平滑度 1 时融合时长应较长，实际 \(d.engine.lastBlendDuration)")
        let jump = meanAbsDelta(before, first)
        #expect(jump < 0.06, "切换首帧应处于融合中而不是硬切，实际差 \(jump)")

        let settle = d.run(1.6) { d.step(section: .groove, intensity: 0.7) }
        #expect(meanV(settle.last!) < 0.12, "融合结束应落到 DARK AMBIENT 低亮度")

        // 平滑度 0 → 快速融合
        var st2 = RedEngineSettings()
        st2.mode = .manual
        st2.manualScene = .redPulse
        st2.transitionSmoothness = 0
        let d2 = Driver(ledCount: 120, settings: st2)
        d2.run(1.0) { d2.step(section: .groove, intensity: 0.6) }
        d2.engine.settings.manualScene = .inferno
        d2.step(section: .groove, intensity: 0.6)
        #expect(d2.engine.lastBlendDuration <= 0.16)

        // reset 回到待机
        d.engine.reset()
        #expect(d.engine.activeScene == .bloodFlow)
        #expect(d.engine.isStandbyActive)
        let after = d.step(silent: true)
        #expect(after.count == 120)
    }

    @Test("频闪保护：短时间反复触发 Drop，白热强调被限制")
    func strobeGuard() {
        var st = RedEngineSettings()
        st.mode = .manual
        st.manualScene = .redPulse
        st.transitionSmoothness = 0
        let d = Driver(ledCount: 60, settings: st)
        d.run(0.5) { d.step(section: .groove, intensity: 0.7) }
        // 每 2 帧切换一次 manualScene → 20 次进入 RED DROP（间隔 0.067s < 0.3s）
        for i in 0..<40 {
            d.engine.settings.manualScene = (i % 2 == 0) ? .redDrop : .redPulse
            d.step(section: .groove, intensity: 0.7)
        }
        #expect(d.engine.dropTriggerCount == 20)
        #expect(d.engine.accentFireCount + Int(d.engine.strobeLimitedEvents) == d.engine.dropTriggerCount)
        #expect(d.engine.strobeLimitedEvents >= 12, "高频反复触发必须被频闪保护拦截，实际 \(d.engine.strobeLimitedEvents)")

        // 关闭频闪保护 → 全部放行
        st.mode = .manual
        st.strobeProtection = false
        let d2 = Driver(ledCount: 60, settings: st)
        d2.run(0.5) { d2.step(section: .groove, intensity: 0.7) }
        for i in 0..<20 {
            d2.engine.settings.manualScene = (i % 2 == 0) ? .redDrop : .redPulse
            d2.step(section: .groove, intensity: 0.7)
        }
        #expect(d2.engine.strobeLimitedEvents == 0)
        #expect(d2.engine.accentFireCount == d2.engine.dropTriggerCount)
    }

    @Test("总亮度上限：masterBrightness 被钳制 ≤0.92，设为 0 时全黑")
    func masterBrightnessCap() {
        var st = RedEngineSettings()
        st.mode = .manual
        st.manualScene = .inferno
        st.masterBrightness = 5
        let s = st.sanitized()
        #expect(s.masterBrightness == RedEngineSettings.maxMasterBrightness)
        let d = Driver(ledCount: 120, settings: st)
        let frames = d.run(2.0) { d.step(section: .groove, intensity: 0.95, rmsDB: -12, bass: 0.9, high: 0.6) }
        for f in frames {
            #expect(maxV(f) <= 0.921, "输出不得超过 0.92 上限，实际 \(maxV(f))")
        }

        // 参数越界被 sanitized
        st.energy = 99; st.speed = 0; st.sensitivity = 99; st.saturation = 99
        st.tailLength = -1; st.pulseStrength = 99; st.transitionSmoothness = 9; st.waveCount = 99
        let c = st.sanitized()
        #expect(c.energy == 1.8 && c.speed == 0.2 && c.sensitivity == 2.0 && c.saturation == 1.5)
        #expect(c.tailLength == 0.05 && c.pulseStrength == 1.6 && c.transitionSmoothness == 1.0 && c.waveCount == 6)

        // 灭灯
        d.engine.settings.masterBrightness = 0
        let black = d.step(section: .groove, intensity: 0.95)
        #expect(maxV(black) == 0, "masterBrightness = 0 应输出全黑")
    }

    @Test("参数实时生效：速度 / 波数 / 尾迹长度改变 BLOOD FLOW 输出")
    func parametersTakeEffectLive() {
        func sample(speed: Float, waves: Int, tail: Float, energy: Float) -> [RGB] {
            var st = RedEngineSettings()
            st.mode = .manual
            st.manualScene = .bloodFlow
            st.speed = speed
            st.waveCount = waves
            st.tailLength = tail
            st.energy = energy
            let d = Driver(ledCount: 180, settings: st)
            d.run(1.0) { d.step(silent: true) }
            return d.step(silent: true)
        }
        let base = sample(speed: 1.0, waves: 3, tail: 0.55, energy: 1.0)
        let fast = sample(speed: 2.5, waves: 3, tail: 0.55, energy: 1.0)
        let moreWaves = sample(speed: 1.0, waves: 6, tail: 0.55, energy: 1.0)
        let longTail = sample(speed: 1.0, waves: 3, tail: 1.0, energy: 1.0)
        let brighter = sample(speed: 1.0, waves: 3, tail: 0.55, energy: 1.8)
        #expect(meanAbsDelta(base, fast) > 0.005, "速度参数应改变输出")
        #expect(meanV(moreWaves) > meanV(base) * 1.05, "波数越多画面越满：\(meanV(moreWaves)) vs \(meanV(base))")
        #expect(meanV(longTail) > meanV(base) * 1.05, "尾迹越长画面越亮：\(meanV(longTail)) vs \(meanV(base))")
        #expect(meanV(brighter) > meanV(base) * 1.25, "能量越高画面越亮")
    }

    @Test("调色板权重 / 方向实时影响渲染输出")
    func paletteRealtimeEffect() {
        var st = RedEngineSettings()
        st.mode = .manual
        st.manualScene = .bloodFlow
        func frame(_ s: RedEngineSettings) -> [RGB] {
            let d = Driver(ledCount: 120, settings: s)
            d.run(1.0) { d.step(silent: true) }
            return d.step(silent: true)
        }
        let base = frame(st)
        // 增加紫红权重 → 画面偏紫
        var purple = st
        purple.palette.darkMagenta = 60
        let purpleFrame = frame(purple)
        let baseB = base.reduce(0) { $0 + $1.b } / Float(base.count)
        let purB = purpleFrame.reduce(0) { $0 + $1.b } / Float(purpleFrame.count)
        #expect(purB > baseB, "提高紫红权重后蓝色成分应上升：\(purB) vs \(baseB)")
        // 饱和度 0 → 灰度
        var gray = st
        gray.saturation = 0
        let g = frame(gray)
        #expect(g.allSatisfy { abs($0.r - $0.g) < 0.01 && abs($0.g - $0.b) < 0.01 }, "饱和度 0 输出应为灰度")
        // 反向 → 与正向镜像
        var rev = st
        rev.palette.direction = .reverse
        let r = frame(rev)
        let fwdMirrored = Array(base.reversed())
        #expect(meanAbsDelta(r, fwdMirrored) < meanAbsDelta(r, base) + 0.02)
    }

    @Test("灯带长度自适应：180 / 240 / 300 像素渲染，图案归一化一致")
    func adaptiveLEDCounts() {
        var st = RedEngineSettings()
        st.mode = .manual
        st.manualScene = .inferno
        var peakFracs: [Float] = []
        var means: [Float] = []
        for n in [180, 240, 300] {
            let d = Driver(ledCount: n, settings: st)
            let fr = d.run(1.5) { d.step(section: .groove, intensity: 0.9, rmsDB: -12, bass: 0.9, high: 0.6) }
            let f = fr.last!
            #expect(f.count == n)
            #expect(maxV(f) <= 0.921)
            peakFracs.append(Float(peakIndex(f)) / Float(n))
            means.append(meanV(f))
            // resize 动态切换
            d.engine.resize(ledCount: n == 180 ? 300 : 180)
            let f2 = d.step(section: .groove, intensity: 0.9)
            #expect(f2.count == (n == 180 ? 300 : 180))
        }
        let spread = peakFracs.max()! - peakFracs.min()!
        #expect(spread < 0.03, "归一化亮度峰值位置应一致，实际 \(peakFracs)")
        #expect(means.max()! - means.min()! < 0.05, "平均亮度应一致，实际 \(means)")
    }

    @Test("端到端：结构测试轨经过分析→节拍→段落→RED 引擎的场景时间线")
    func structuredTrackPipelineMapping() {
        let sr = 48000.0
        let hop = 512
        let (samples, marks) = SynthSignals.structuredTrack(sampleRate: sr)
        let analyzer = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop, noiseFloorDB: -65, silenceThresholdDB: -45)
        let tracker = BeatTracker(sampleRate: sr, hopSize: hop)
        let detector = SectionDetector(sampleRate: sr, hopSize: hop, silenceThresholdDB: -45)
        let engine = RedSceneEngine(ledCount: 180)
        let chunk = Int(sr)
        var idx = 0
        var lastFeatureTime = 0.0
        var timeline: [(time: Double, scene: RedScene, section: MusicSection)] = []
        var lastScene: RedScene = .bloodFlow
        var lastSection: MusicSection = .idle
        while idx < samples.count {
            let end = min(idx + chunk, samples.count)
            for f in analyzer.ingest(Array(samples[idx..<end])) {
                _ = tracker.process(f)
                let sec = detector.process(f, beat: tracker.state)
                let dt = lastFeatureTime == 0 ? 1.0 / 93.75 : f.time - lastFeatureTime
                lastFeatureTime = f.time
                let frame = engine.render(RenderInput(time: f.time, dt: Float(dt), features: f, beat: tracker.state, section: sec))
                if frame.count != 180 { Issue.record("帧长度错误") }
                if engine.activeScene != lastScene || sec.section != lastSection {
                    timeline.append((f.time, engine.activeScene, sec.section))
                    lastScene = engine.activeScene
                    lastSection = sec.section
                }
            }
            idx = end
        }
        func mark(_ name: String) -> Double { marks.first(where: { $0.name == name })!.time }
        let buildStart = mark("buildUp")
        let dropStart = mark("drop")
        let breakStart = mark("break")
        let silenceStart = mark("silence")

        print("RED 场景时间线：", timeline.map {
            String(format: "%.1fs:%@(%@)", $0.time, $0.scene.title, $0.section.rawValue)
        }.joined(separator: " → "))

        func scene(in range: Range<Double>) -> Set<RedScene> {
            var s = Set<RedScene>()
            var cur: RedScene = .bloodFlow
            for item in timeline {
                if item.time <= range.lowerBound { cur = item.scene }
                if item.time > range.lowerBound && item.time <= range.upperBound { s.insert(item.scene) }
            }
            s.insert(cur)
            return s
        }
        // Groove：RED PULSE（或持续高能进入 INFERNO）
        let grooveSet = scene(in: (mark("groove") + 2)..<(buildStart - 0.5))
        #expect(grooveSet.contains(.redPulse) || grooveSet.contains(.inferno), "Groove 段场景: \(grooveSet)")
        #expect(grooveSet.contains(.redPulse), "Groove 起始阶段应出现 RED PULSE，实际 \(grooveSet)")
        // Build Up → FIRE CHASER
        let buildSet = scene(in: (buildStart + 2)..<(dropStart - 0.3))
        #expect(buildSet.contains(.fireChaser), "Build Up 段场景: \(buildSet)")
        // Drop → RED DROP
        let dropSet = scene(in: (dropStart + 0.5)..<(dropStart + 3.0))
        #expect(dropSet.contains(.redDrop), "Drop 段场景: \(dropSet)")
        // Break → ACID TRANCE / 低亮 BLOOD FLOW
        let breakSet = scene(in: (breakStart + 1.5)..<(silenceStart - 0.5))
        #expect(breakSet.contains(.acidTrance) || breakSet.contains(.bloodFlow), "Break 段场景: \(breakSet)")
        // 结束静音 → BLOOD FLOW 待机
        #expect(engine.activeScene == .bloodFlow)
        #expect(engine.isStandbyActive, "曲终静音超过 settle 后应回到待机")
        #expect(engine.transitionCount >= 3)
    }
}
