import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("Genre Engine 2.0（多音乐风格灯光系统）")
struct GenreTests {

    static let dt = 1.0 / 30.0

    // MARK: - 合成输入与统计

    static func input(
        t: Double,
        bpm: Double = 124,
        section: MusicSection = .groove,
        intensity: Float = 0.65,
        rmsDB: Float = -14,
        bass: Float = 0.7,
        mid: Float = 0.5,
        high: Float = 0.35,
        transient: Float = 0.2,
        lowFlux: Float = 0.3,
        silent: Bool = false
    ) -> RenderInput {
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
        f.transient = silent ? 0 : transient
        f.isSilent = silent
        f.spectrum = [Float](repeating: silent ? 0 : 0.4, count: 64)
        var beat = BeatState()
        beat.bpm = silent ? 0 : bpm
        beat.locked = !silent
        beat.confidence = silent ? 0 : 0.9
        beat.phase = beats.truncatingRemainder(dividingBy: 1)
        beat.beatCount = Int(beats)
        beat.timeSinceLastBeat = beat.phase * 60.0 / bpm
        var s = SectionState()
        s.section = silent ? .idle : section
        s.intensity = silent ? 0 : intensity
        s.buildProgress = section == .buildUp ? 0.6 : 0
        return RenderInput(time: t, dt: Float(dt), features: f, beat: beat, section: s)
    }

    static func defaultRed(master: Float = 0.85) -> RedEngineSettings {
        var r = RedEngineSettings()
        r.masterBrightness = master
        return r
    }

    static func makeEngine(_ id: GenreID, red: RedEngineSettings = defaultRed(), ledCount: Int = 180) -> GenreEngine {
        var cfg = GenreEngineSettings()
        cfg.activeGenre = id
        return GenreEngine(ledCount: ledCount, settings: cfg, redSettings: red)
    }

    @discardableResult
    static func run(_ eng: GenreEngine, frames: Int, t: inout Double, _ make: (Double) -> RenderInput) -> [[RGB]] {
        var out: [[RGB]] = []
        out.reserveCapacity(frames)
        for _ in 0..<frames {
            t += dt
            out.append(eng.render(make(t)))
        }
        return out
    }

    static func grooveInput(_ t: Double) -> RenderInput {
        input(t: t, section: .groove, intensity: 0.65, rmsDB: -14, bass: 0.7, mid: 0.5, high: 0.35, lowFlux: 0.3)
    }

    static func stats(_ f: [RGB]) -> (mean: Float, peak: Float, r: Float, g: Float, b: Float) {
        var m: Float = 0, pk: Float = 0, rs: Float = 0, gs: Float = 0, bs: Float = 0
        for c in f {
            let v = max(c.r, max(c.g, c.b))
            pk = max(pk, v); m += v
            rs += c.r; gs += c.g; bs += c.b
        }
        let n = Float(max(f.count, 1))
        return (m / n, pk, rs / n, gs / n, bs / n)
    }

    static func avgMean(_ frames: [[RGB]]) -> Float {
        frames.reduce(Float(0)) { $0 + stats($1).mean } / Float(max(frames.count, 1))
    }

    /// 相邻帧平均逐像素最大通道差（衡量“闪动快慢”）
    static func meanDelta(_ frames: [[RGB]]) -> Float {
        guard frames.count > 1 else { return 0 }
        var total: Float = 0
        for i in 1..<frames.count {
            let a = frames[i - 1], b = frames[i]
            let n = min(a.count, b.count)
            var d: Float = 0
            for k in 0..<n {
                d += abs(max(a[k].r, max(a[k].g, a[k].b)) - max(b[k].r, max(b[k].g, b[k].b)))
            }
            total += d / Float(max(n, 1))
        }
        return total / Float(frames.count - 1)
    }

    static func frameDiff(_ a: [RGB], _ b: [RGB]) -> Float {
        let n = min(a.count, b.count)
        var d: Float = 0
        for i in 0..<n {
            d += abs(a[i].r - b[i].r) + abs(a[i].g - b[i].g) + abs(a[i].b - b[i].b)
        }
        return d / Float(max(n, 1))
    }

    static func maxPixelDelta(_ a: [RGB], _ b: [RGB]) -> Float {
        let n = min(a.count, b.count)
        var d: Float = 0
        for i in 0..<n {
            d = max(d, max(abs(a[i].r - b[i].r), max(abs(a[i].g - b[i].g), abs(a[i].b - b[i].b))))
        }
        return d
    }

    static func assertLegal(_ frames: [[RGB]], ledCount: Int, sourceLocation: SourceLocation = #_sourceLocation) {
        for f in frames {
            #expect(f.count == ledCount, sourceLocation: sourceLocation)
            for c in f {
                #expect(c.r.isFinite && c.g.isFinite && c.b.isFinite, sourceLocation: sourceLocation)
                #expect(c.r >= 0 && c.g >= 0 && c.b >= 0, sourceLocation: sourceLocation)
                #expect(max(c.r, max(c.g, c.b)) <= 0.921, sourceLocation: sourceLocation)
            }
        }
    }

    // MARK: - 1. 调色板逐项核对任务书

    @Test("八个 Profile 定义齐全，七个内置调色板与任务书色值逐项一致")
    func palettesMatchSpec() {
        #expect(GenreID.allCases.count == 8)
        #expect(GenreID.builtIns.count == 7)
        #expect(GenreID.allCases.map(\.displayName) == ["TECH HOUSE", "REGGAETON", "HIP-HOP", "AFROBEATS", "AMAPIANO", "R&B", "EDM / POP", "CUSTOM"])
        #expect(GenreID.allCases.map(\.code) == ["PROFILE 01", "PROFILE 02", "PROFILE 03", "PROFILE 04", "PROFILE 05", "PROFILE 06", "PROFILE 07", "PROFILE 08"])

        let expected: [GenreID: [UInt32]] = [
            .techHouse: [0x10070A, 0x4B0710, 0xAA1428, 0xFF3146, 0xFF784C],
            .reggaeton: [0x150912, 0x57162D, 0xAB315F, 0xF06B5A, 0xFFC078],
            .hipHop: [0x0A0A0C, 0x27110E, 0x7C321F, 0xD58A45, 0xF4D5AC, 0x172746],
            .afrobeats: [0x1A0B0C, 0x70212B, 0xBA447C, 0xD94F37, 0xF49A43, 0xFFD36E],
            .amapiano: [0x0D1020, 0x352744, 0x765184, 0xC38A57, 0xE9B981],
            .rnb: [0x0B0A18, 0x2D2044, 0x664A7B, 0xA75D83, 0xE1B9AC],
            .edmPop: [0x100D20, 0x383078, 0x754C9C, 0xDA536E, 0xFFE0BD],
        ]
        for (id, hexes) in expected {
            let colors = GenreProfiles.colors(for: id)
            #expect(colors.map(\.hex) == hexes, "\(id.rawValue) 调色板色值")
            #expect(colors.allSatisfy { $0.weight > 0 }, "\(id.rawValue) 颜色权重应为正")
            let p = GenreProfiles.builtIn(id)
            #expect(p.id == id)
            #expect(p.colors.map(\.hex) == hexes)
            #expect(p.displayName == id.displayName)
            #expect(!p.summary.isEmpty && !p.keywords.isEmpty)
        }
        // 自定义标称
        #expect(GenreProfiles.colors(for: .custom).isEmpty)

        // Tech House 2.0：通过 RedPaletteSettings.customHexes 把 1.0 预设色映射到任务书五色（保留旧权重深红为主）
        let legacy = GenreProfiles.techHousePalette
        #expect(legacy.customHexes[RedPalettePreset.deepBloodRed.rawValue] == 0x10070A)
        #expect(legacy.customHexes[RedPalettePreset.darkCrimson.rawValue] == 0x4B0710)
        #expect(legacy.customHexes[RedPalettePreset.scarletRed.rawValue] == 0xAA1428)
        #expect(legacy.customHexes[RedPalettePreset.hotRed.rawValue] == 0xFF3146)
        #expect(legacy.customHexes[RedPalettePreset.lavaOrange.rawValue] == 0xFF784C)
        // 深红为主：deep + dark 权重 > 60%
        #expect(legacy.deepBloodRed + legacy.darkCrimson > 60)
        #expect(legacy.deepBloodRed > legacy.scarletRed && legacy.scarletRed > legacy.lavaOrange)
    }

    @Test("七个内置 Profile 的动态参数各不相同（不是只换颜色）")
    func profilesHaveDistinctMotion() {
        let motions = GenreID.builtIns.map { GenreProfiles.builtIn($0).motion }
        for i in 0..<motions.count {
            for j in (i + 1)..<motions.count {
                #expect(motions[i] != motions[j], "第 \(i) 与第 \(j) 个 Profile 运动参数不应相同")
            }
        }
        let th = GenreProfiles.builtIn(.techHouse).motion
        let re = GenreProfiles.builtIn(.reggaeton).motion
        let hh = GenreProfiles.builtIn(.hipHop).motion
        let af = GenreProfiles.builtIn(.afrobeats).motion
        let am = GenreProfiles.builtIn(.amapiano).motion
        let rb = GenreProfiles.builtIn(.rnb).motion
        let ed = GenreProfiles.builtIn(.edmPop).motion

        // Tech House：保留 RED 节点（中心扩散脉冲、冲刺、冷却最长）
        #expect(th.pulsePattern == .centerOut)
        #expect(th.impact == .crimsonBurst)
        // Reggaeton：错位脉冲 + 短距左右交替追逐 + 弹性
        #expect(re.pulsePattern == .stagger)
        #expect(re.chaseSpan < 0.5 && re.pulseElastic > 0.3)
        #expect(re.flowDirection == .alternate)
        // Hip-Hop：暗场 + 暖白瞬态强调 + 重冲击
        #expect(hh.darkGap >= 0.7)
        #expect(hh.transientAccent >= 0.4)
        #expect(hh.impact == .amberPunch)
        // Afrobeats：暖色平滑 + 错位
        #expect(af.pulsePattern == .stagger && af.darkGap == 0)
        // Amapiano：长尾迹、慢速、低频控制
        #expect(am.tailLength > 0.7)
        #expect(am.impactFlash == false)
        #expect(am.tailLength > th.tailLength)
        // R&B：零追逐、无闪、最慢、轻微响应
        #expect(rb.chaseCount == 0 && rb.grooveChase == 0)
        #expect(rb.impactFlash == false)
        #expect(rb.groovePulse < 0.2)
        #expect(rb.tailLength > 0.7 && am.tailLength > rb.tailLength)
        // EDM：流动最快、Build 增益明显、Drop 允许闪
        #expect(ed.flowSpeed == GenreID.builtIns.map { GenreProfiles.builtIn($0).motion.flowSpeed }.max())
        #expect(ed.impactFlash == true)
        #expect(ed.buildGain > rb.buildGain)
        // 禁止持续高频频闪：任何风格脉冲衰减/亮度上限都在安全范围
        for id in GenreID.builtIns {
            let m = GenreProfiles.builtIn(id).motion
            #expect(m.impactDuration <= 4.5)
            #expect(m.impactCooldown >= 3.0, "\(id.rawValue) Drop 冷却应 ≥ 3 秒")
        }
    }

    // MARK: - 2. 统一渲染器

    @Test("同一套渲染器：相同输入下七个 Profile 输出两两不同，全部合法且不超过亮度上限")
    func rendererProducesDistinctLegalFrames() {
        var finalFrames: [GenreID: [RGB]] = [:]
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            let frames = Self.run(eng, frames: 150, t: &t) { Self.grooveInput($0) }
            Self.assertLegal(frames, ledCount: 180)
            #expect(Self.stats(frames.last!).mean > 0.04, "\(id.rawValue) 稳定律动不应全黑")
            finalFrames[id] = frames.last
        }
        let ids = GenreID.builtIns
        for i in 0..<ids.count {
            for j in (i + 1)..<ids.count {
                let d = Self.frameDiff(finalFrames[ids[i]]!, finalFrames[ids[j]]!)
                #expect(d > 0.02, "\(ids[i].rawValue) 与 \(ids[j].rawValue) 画面应明显不同（差异 \(d)）")
            }
        }
    }

    @Test("色彩约束：暖色风格不出现绿/蓝主导，紫系风格不出现绿色跳变")
    func colorConstraintsHold() {
        let warmLaw: [GenreID] = [.techHouse, .reggaeton, .afrobeats, .hipHop]
        let coolLaw: [GenreID] = [.amapiano, .rnb, .edmPop]
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            let frames = Self.run(eng, frames: 150, t: &t) { Self.grooveInput($0) }
            var sr: Float = 0, sg: Float = 0, sb: Float = 0
            for f in frames {
                for c in f {
                    if warmLaw.contains(id) {
                        #expect(c.g <= c.r + 0.02, "\(id.rawValue) 暖色风格不应出现绿色主导像素")
                    } else if coolLaw.contains(id) {
                        #expect(c.g <= max(c.r, c.b) + 0.02, "\(id.rawValue) 不应出现绿色主导像素")
                    }
                    sr += c.r; sg += c.g; sb += c.b
                }
            }
            let n = Float(max(frames.count * 180, 1))
            sr /= n; sg /= n; sb /= n
            switch id {
            case .techHouse: #expect(sr > sg * 3 && sr > sb * 2)
            case .reggaeton: #expect(sr > sg && sr > sb && sg > sb * 0.5, "莓红珊瑚琥珀：红最多、含暖金")
            case .hipHop: #expect(sr > sg && sr > sb)
            case .afrobeats: #expect(sr > sg && sg > sb, "暖色：红 > 绿(金橙) > 蓝")
            case .amapiano: #expect(sb > sg && sr > sg, "深紫底 + 暖金：蓝紫高于绿，且含红金")
            case .rnb: #expect(sb > sg && sr > sg, "午夜紫与玫瑰")
            case .edmPop: #expect(sb > sg && sr > sg)
            case .custom: break
            }
        }
    }

    // MARK: - 3. Tech House 兼容路径

    @Test("Tech House 内置 Profile 复用旧 RED 引擎与 2.0 暗黑猩红调色板，原有 RED 场景保持工作")
    func techHouseUsesLegacyEngine() {
        var red = Self.defaultRed()
        red.mode = .auto
        var cfg = GenreEngineSettings()
        cfg.activeGenre = .techHouse
        let eng = GenreEngine(ledCount: 180, settings: cfg, redSettings: red)

        // 静音待机
        var t = 0.0
        let idle = Self.run(eng, frames: 60, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
        #expect(eng.state == .idle && eng.isStandbyActive)
        #expect(eng.legacyActiveScene == .bloodFlow, "默认待机应为 BLOOD FLOW")
        let idleStats = Self.stats(idle.last!)
        #expect(idleStats.mean > 0.01 && idleStats.mean < 0.45)
        #expect(idleStats.r > idleStats.g && idleStats.r > idleStats.b, "待机仍是深红主色")
        Self.assertLegal(idle, ledCount: 180)

        // 律动
        let groove = Self.run(eng, frames: 190, t: &t) { Self.grooveInput($0) }
        #expect(eng.state == .groove)
        #expect(eng.legacyActiveScene != nil && eng.legacyActiveScene != .bloodFlow)
        let grooveTailPeak = groove.suffix(90).map { Self.stats($0).peak }.max() ?? 0
        #expect(grooveTailPeak > 0.5, "Tech House 律动应保留 RED PULSE 级别的亮度脉冲（\(grooveTailPeak)）")
        #expect(Self.stats(groove.last!).r >= Self.stats(groove.last!).g)

        // 与独立 RedSceneEngine 使用 2.0 调色板逐帧一致（仅参数映射，没有另写一套红色算法）
        var red2 = red
        red2.palette = GenreProfiles.techHousePalette
        let standalone = RedSceneEngine(ledCount: 180, settings: red2)
        let eng2 = GenreEngine(ledCount: 180, settings: cfg, redSettings: red)
        var t1 = 0.0, t2 = 0.0
        for _ in 0..<45 {
            t1 += Self.dt; t2 += Self.dt
            let idle = Self.input(t: t1, section: .idle, silent: true)
            _ = eng2.render(idle)
            _ = standalone.render(idle)
        }
        var maxDiff: Float = 0
        for _ in 0..<60 {
            t1 += Self.dt; t2 += Self.dt
            let a = eng2.render(Self.grooveInput(t1))
            let b = standalone.render(Self.grooveInput(t2))
            maxDiff = max(maxDiff, Self.maxPixelDelta(a, b))
        }
        #expect(maxDiff < 0.005, "Tech House 内置路径应与旧 RED 引擎输出一致（最大差 \(maxDiff)）")

        // 旧 RED 手动场景仍可锁定（MANUAL）
        var cfgManual = GenreEngineSettings()
        cfgManual.autoLighting = false
        var redManual = Self.defaultRed()
        redManual.mode = .manual
        redManual.manualScene = .fireChaser
        let engM = GenreEngine(ledCount: 180, settings: cfgManual, redSettings: redManual)
        var tm = 0.0
        _ = Self.run(engM, frames: 45, t: &tm) { Self.grooveInput($0) }
        #expect(engM.legacyActiveScene == .fireChaser)
        #expect(engM.state == .buildBreak) // 旧场景 FIRECHASER 映射为 BUILD（持续运行态），不是 IDLE
        #expect(engM.dropCount == 0)
        #expect(engM.isStandbyActive == false)
    }

    // MARK: - 4. 四状态机

    @Test("静音进入 IDLE 低亮度待机，检测到音乐进入 GROOVE，再次长时间静音回到 IDLE")
    func idleGrooveIdleLifecycle() {
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            let idle = Self.run(eng, frames: 75, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            #expect(eng.state == .idle && eng.isStandbyActive, "\(id.rawValue) 静音应 IDLE")
            #expect(Self.avgMean(idle) < 0.30, "\(id.rawValue) IDLE 应低亮度")
            #expect(Self.stats(idle.last!).mean > 0.005, "\(id.rawValue) IDLE 应为柔和颜色流动而非全黑")

            let grooveFrames = id == .techHouse ? 200 : 45
            let groove = Self.run(eng, frames: grooveFrames, t: &t) { Self.grooveInput($0) }
            #expect(eng.state == .groove && !eng.isStandbyActive, "\(id.rawValue) 音乐进入应 GROOVE")
            #expect(Self.avgMean(Array(groove.suffix(30))) > 0.03)

            _ = Self.run(eng, frames: 200, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            #expect(eng.state == .idle && eng.isStandbyActive, "\(id.rawValue) 静音 5 秒应回到 IDLE")
        }
    }

    @Test("七个内置 Profile 都走统一状态机：IDLE → GROOVE → BUILD → DROP，状态说明同步更新")
    func fourStateProgressionAcrossGenres() {
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            #expect(eng.state == .idle && eng.stateDetail == "待机")

            let grooveFrames = id == .techHouse ? 190 : 60
            _ = Self.run(eng, frames: grooveFrames, t: &t) { Self.grooveInput($0) }
            #expect(eng.state == .groove, "\(id.rawValue) GROOVE")
            #expect(eng.stateDetail == "律动")

            _ = Self.run(eng, frames: 90, t: &t) { Self.input(t: $0, section: .buildUp, intensity: 0.8, rmsDB: -13, bass: 0.7, mid: 0.5, high: 0.4, lowFlux: 0.3) }
            #expect(eng.state == .buildBreak, "\(id.rawValue) BUILD UP 应进入 BUILD/BREAK")
            #expect(eng.stateDetail == "BUILD UP")
            #expect(eng.buildAmount > eng.breakAmount)

            _ = Self.run(eng, frames: 30, t: &t) { Self.input(t: $0, section: .drop, intensity: 0.95, rmsDB: -10, bass: 0.95, mid: 0.6, high: 0.5, lowFlux: 0.6) }
            #expect(eng.state == .dropImpact, "\(id.rawValue) DROP 应进入 DROP/IMPACT")
            #expect(eng.dropCount >= 1)
            #expect(eng.stateChangeCount >= 3)
        }
    }

    @Test("Break 段：进入 BUILD/BREAK 的 BREAK 一侧，亮度低于 groove")
    func breakSectionLowersEnergy() {
        for id in [GenreID.reggaeton, .afrobeats, .edmPop] {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            let groove = Self.run(eng, frames: 150, t: &t) { Self.grooveInput($0) }
            let grooveMean = Self.avgMean(Array(groove.suffix(45)))
            let brk = Self.run(eng, frames: 150, t: &t) { Self.input(t: $0, section: .breakSection, intensity: 0.3, rmsDB: -22, bass: 0.35, mid: 0.25, high: 0.15, lowFlux: 0.1) }
            #expect(eng.state == .buildBreak, "\(id.rawValue) BREAK 应进入状态 03")
            #expect(eng.stateDetail == "BREAK")
            #expect(eng.breakAmount > eng.buildAmount)
            let breakMean = Self.avgMean(Array(brk.suffix(45)))
            #expect(breakMean < grooveMean, "\(id.rawValue) BREAK 应低于 GROOVE（\(breakMean) vs \(grooveMean)）")
            #expect(eng.dropCount == 0)
        }
    }

    @Test("Build Up 逐步提亮；Drop 是短时提升并受冷却限制，不会持续高频频闪")
    func buildAndDropDynamics() {
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            let groove = Self.run(eng, frames: 120, t: &t) { Self.grooveInput($0) }
            let grooveMean = Self.avgMean(Array(groove.suffix(45)))
            let build = Self.run(eng, frames: 120, t: &t) { Self.input(t: $0, section: .buildUp, intensity: 0.85, rmsDB: -12, bass: 0.75, mid: 0.55, high: 0.45, lowFlux: 0.35) }
            let buildMean = Self.avgMean(Array(build.suffix(45)))
            if id != .hipHop { // Hip-Hop 刻意留暗场，Build 增益小
                #expect(buildMean > grooveMean, "\(id.rawValue) BUILD 应比 GROOVE 亮（\(buildMean) vs \(grooveMean)）")
            }
            #expect(eng.state == .buildBreak)

            let dropIn = { (tt: Double) in
                Self.input(t: tt, section: .drop, intensity: 0.98, rmsDB: -9, bass: 0.98, mid: 0.65, high: 0.55, lowFlux: 0.7)
            }
            let drop = Self.run(eng, frames: 18, t: &t, dropIn)
            Self.assertLegal(drop, ledCount: 180)
            #expect(eng.state == .dropImpact)
            let dropsAfterTrigger = eng.dropCount
            // 峰值高于 groove 均值；Drop 峰值不超过亮度上限
            let dropPeak = drop.map { Self.stats($0).peak }.max() ?? 0
            #expect(dropPeak > grooveMean + 0.05, "\(id.rawValue) Drop 应有可见强调（峰 \(dropPeak) vs groove \(grooveMean)）")
            #expect(dropPeak <= 0.921)

            // 继续 3 秒：冷却期内不重复触发 Drop，状态回到非 DROP 或保持单次
            _ = Self.run(eng, frames: 90, t: &t, dropIn)
            #expect(eng.dropCount == dropsAfterTrigger, "\(id.rawValue) Drop 冷却期内不应重复触发")
        }
    }

    @Test("持续高能段落：冷却结束后不会反复 DROP，只在刚进入 Drop 段时强调一次")
    func sustainedDropSectionTriggersOnce() {
        for id in [GenreID.reggaeton, .hipHop, .afrobeats, .edmPop, .rnb] {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            _ = Self.run(eng, frames: 60, t: &t) { Self.grooveInput($0) }
            var dropStartT = 0.0
            var firstFrame = true
            let frames = 360 // 12 秒持续 Drop 段
            for _ in 0..<frames {
                t += Self.dt
                if firstFrame { dropStartT = t; firstFrame = false }
                var inp = Self.input(t: t, section: .drop, intensity: 0.95, rmsDB: -10, bass: 0.95, mid: 0.6, high: 0.5, lowFlux: 0.55)
                inp.section.timeInSection = (t - dropStartT)
                _ = eng.render(inp)
            }
            #expect(eng.dropCount == 1, "\(id.rawValue) 持续 Drop 段 12 秒内只应触发 1 次（实际 \(eng.dropCount)）")
            #expect(eng.state != .dropImpact, "\(id.rawValue) 强调结束后应离开 DROP 状态")
        }
    }

    @Test("启动前 3 秒不误触 Drop；Auto Lighting 关闭时锁定 GROOVE 不进入 BUILD / DROP")
    func noEarlyDropAndManualLock() {
        // 稳定 groove 段（含强低频）不应触发 Drop
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            _ = Self.run(eng, frames: 150, t: &t) { Self.grooveInput($0) }
            #expect(eng.dropCount == 0, "\(id.rawValue) 稳定律动不应误触 Drop")
        }

        // Auto Lighting OFF：手动锁 GROOVE
        for id in [GenreID.reggaeton, .hipHop, .edmPop, .rnb] {
            var cfg = GenreEngineSettings()
            cfg.activeGenre = id
            cfg.autoLighting = false
            let eng = GenreEngine(ledCount: 180, settings: cfg, redSettings: Self.defaultRed())
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            _ = Self.run(eng, frames: 60, t: &t) { Self.grooveInput($0) }
            _ = Self.run(eng, frames: 90, t: &t) { Self.input(t: $0, section: .drop, intensity: 0.98, rmsDB: -9, bass: 0.98, mid: 0.65, high: 0.55, lowFlux: 0.7) }
            #expect(eng.state == .groove, "\(id.rawValue) 手动模式应锁定 GROOVE")
            #expect(eng.dropCount == 0)
            #expect(eng.buildAmount == 0 || eng.state == .groove)
        }
    }

    // MARK: - 5. 风格性格

    @Test("风格性格：R&B 最柔不闪、Hip-Hop 暗场留白反差大、Amapiano 慢速长尾、EDM 动态最强")
    func genrePersonalities() {
        var deltas: [GenreID: Float] = [:]
        var peaks: [GenreID: Float] = [:]
        var means: [GenreID: Float] = [:]
        var minMeans: [GenreID: Float] = [:]
        for id in GenreID.builtIns {
            let eng = Self.makeEngine(id)
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            let groove = Self.run(eng, frames: 165, t: &t) { Self.grooveInput($0) }
            let tail = Array(groove.suffix(120))
            deltas[id] = Self.meanDelta(tail)
            peaks[id] = tail.map { Self.stats($0).peak }.max() ?? 0
            means[id] = Self.avgMean(tail)
            minMeans[id] = tail.map { Self.stats($0).mean }.min() ?? 1
        }
        // R&B：最平滑、无追逐、峰值受限
        #expect(deltas[.rnb]! < 0.012, "R&B 相邻帧差应极小（\(deltas[.rnb]!)）")
        #expect(peaks[.rnb]! < 0.45, "R&B 不应有爆发峰值")
        #expect(deltas[.rnb]! < deltas[.amapiano]!)
        #expect(deltas[.amapiano]! < deltas[.edmPop]!)
        #expect(peaks[.amapiano]! < 0.60, "Amapiano 柔和，不尖锐")
        // Hip-Hop：暗场与冲击反差（峰值 / 均值 高，存在接近全黑的帧）
        #expect(minMeans[.hipHop]! < 0.03, "Hip-Hop 应有明显暗场（最小帧均值 \(minMeans[.hipHop]!)）")
        #expect(peaks[.hipHop]! / max(means[.hipHop]!, 0.001) > 3.0, "Hip-Hop 反差应强烈")
        #expect(deltas[.hipHop]! > deltas[.afrobeats]!)
        // EDM：Groove 动态最大（速度、追逐、亮暗变化）
        #expect(deltas[.edmPop]! > 0.03)
        #expect(peaks[.edmPop]! > 0.7)
        // Tech House：保持强脉冲律动，红色主导
        #expect(peaks[.techHouse]! > 0.65)
        #expect(deltas[.techHouse]! > 0.03)
        // Afrobeats / Reggaeton：中等平滑、有能量
        #expect(means[.afrobeats]! > 0.12 && means[.reggaeton]! > 0.12)
        #expect(AudioFeatures().isSilent, "占位校验：默认特征为空闲")
    }

    @Test("R&B 的 Drop 是温柔潮起而非 Techno 式闪烁；频闪保护会拦掉 Drop 闪光")
    func rnbSoftDropAndStrobeGuard() {
        // R&B Drop 输出增幅温和、帧差小
        let eng = Self.makeEngine(.rnb)
        var t = 0.0
        _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
        let groove = Self.run(eng, frames: 150, t: &t) { Self.grooveInput($0) }
        let grooveMean = Self.avgMean(Array(groove.suffix(60)))
        let drop = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .drop, intensity: 0.98, rmsDB: -9, bass: 0.98, mid: 0.65, high: 0.55, lowFlux: 0.7) }
        #expect(eng.state == .dropImpact)
        let dropStats = Self.stats(drop.first!)
        #expect(dropStats.peak < 0.45, "R&B 高潮不应出现高亮爆发（峰 \(dropStats.peak)）")
        #expect(Self.avgMean(Array(drop.prefix(12))) - grooveMean < 0.14)
        #expect(Self.meanDelta(Array(drop.prefix(12))) < 0.03)
        Self.assertLegal(drop, ledCount: 180)

        // impactShape：flashAllowed=false 时没有任何 flash 通道
        let blocked = GenreFieldRenderer.impactShape(.crimsonBurst, age: 0.01, duration: 2.0, flashAllowed: false)
        let allowed = GenreFieldRenderer.impactShape(.crimsonBurst, age: 0.01, duration: 2.0, flashAllowed: true)
        #expect(blocked.flash == 0)
        #expect(allowed.flash > 0.5)
        // R&B / Amapiano 的 impact 样式本身也不含闪
        let rose = GenreFieldRenderer.impactShape(.roseBloom, age: 0.01, duration: 2.0, flashAllowed: true)
        #expect(rose.flash == 0 && rose.boost > 0)
        let gold = GenreFieldRenderer.impactShape(.goldLift, age: 0.01, duration: 2.0, flashAllowed: true)
        #expect(gold.flash == 0 && gold.boost > 0)
    }

    // MARK: - 6. Custom Profile

    @Test("Custom：颜色、比例、速度、亮度、尾迹、响应、过渡时间与模板全部映射到统一 Profile；sanitized 钳制越界")
    func customProfileParametersAndSanitize() {
        let id = UUID()
        let c = CustomGenreProfile(
            id: id, name: "Crimson Night",
            primaryHex: 0xFF0000, secondaryHex: 0x00FF00, accentHex: 0x0000FF,
            primaryRatio: 60, secondaryRatio: 30, accentRatio: 10,
            brightness: 0.8, flowSpeed: 1.5, beatSensitivity: 1.4, lowResponse: 1.6,
            tailLength: 0.7, transitionSeconds: 1.2, template: .afrobeats
        )
        let p = GenreProfiles.custom(c)
        #expect(p.id == .custom)
        #expect(p.customProfileID == id)
        #expect(p.displayName == "Crimson Night")
        #expect(p.colors.map(\.hex) == [0xFF0000, 0x00FF00, 0x0000FF])
        #expect(abs(p.colors[0].weight - 60) < 0.01 && abs(p.colors[1].weight - 30) < 0.01 && abs(p.colors[2].weight - 10) < 0.01)
        #expect(p.brightnessTrim == 0.8)
        #expect(p.sensitivityScale == 1.4)
        #expect(p.transitionSeconds == 1.2)
        let base = GenreProfiles.builtIn(.afrobeats).motion
        #expect(abs(p.motion.flowSpeed - base.flowSpeed * 1.5) < 0.0001)
        #expect(abs(p.motion.chaseSpeed - base.chaseSpeed * 1.5) < 0.0001)
        #expect(p.motion.tailLength == 0.7)
        #expect(p.motion.lowResponse == 1.6)
        #expect(p.motion.impactAccentIndex == 2)
        // 模板不同 → 动态不同
        var c2 = c; c2.template = .rnb
        let p2 = GenreProfiles.custom(c2)
        #expect(p2.motion != p.motion)
        #expect(p2.motion.chaseCount == 0)
        // 比例会归一化（不要求和为 100）
        var c3 = c; c3.primaryRatio = 6; c3.secondaryRatio = 3; c3.accentRatio = 1
        let p3 = GenreProfiles.custom(c3)
        #expect(abs(p3.colors[0].weight - 60) < 0.01)

        // sanitized：钳制
        var bad = CustomGenreProfile()
        bad.name = "   "
        bad.primaryHex = 0xFFFF_FFFF
        bad.primaryRatio = 500; bad.secondaryRatio = -5; bad.accentRatio = 0
        bad.brightness = 9; bad.flowSpeed = 99; bad.beatSensitivity = 0; bad.lowResponse = -3
        bad.tailLength = 5; bad.transitionSeconds = 0; bad.template = .custom
        let s = bad.sanitized()
        #expect(s.name == "My Custom")
        #expect(s.primaryHex <= 0xFFFFFF)
        #expect(s.primaryRatio == 100 && s.secondaryRatio == 0 && s.accentRatio == 0)
        #expect(s.brightness == 1.0)
        #expect(s.flowSpeed == 2.5)
        #expect(s.beatSensitivity == 0.3)
        #expect(s.lowResponse == 0)
        #expect(s.tailLength == 1.0)
        #expect(s.transitionSeconds == 0.1)
        #expect(s.template == .techHouse)
        var zeroRatio = CustomGenreProfile(); zeroRatio.primaryRatio = 0; zeroRatio.secondaryRatio = 0; zeroRatio.accentRatio = 0
        #expect(zeroRatio.sanitized().primaryRatio == 55 && zeroRatio.sanitized().secondaryRatio == 30 && zeroRatio.sanitized().accentRatio == 15)
        var longName = CustomGenreProfile(); longName.name = String(repeating: "A", count: 60)
        #expect(longName.sanitized().name.count == CustomGenreProfile.maxNameLength)
        var low = CustomGenreProfile(); low.brightness = 0.01
        #expect(low.sanitized().brightness == 0.25)
    }

    @Test("Custom 渲染：颜色生效，亮度/速度/低频响应/灵敏度改变输出特征")
    func customProfileRendering() {
        func drive(_ c: CustomGenreProfile, frames: Int = 150) -> (frames: [[RGB]], eng: GenreEngine) {
            var cfg = GenreEngineSettings()
            cfg.activeGenre = .custom
            cfg.customProfiles = [c]
            cfg.selectedCustomID = c.id
            let eng = GenreEngine(ledCount: 180, settings: cfg, redSettings: Self.defaultRed())
            var t = 0.0
            _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
            let f = Self.run(eng, frames: frames, t: &t) { Self.grooveInput($0) }
            return (f, eng)
        }
        var red = CustomGenreProfile(name: "Crimson Night", primaryHex: 0xFF1A2E, secondaryHex: 0x5A0010, accentHex: 0xFFD0A0,
                                     primaryRatio: 70, secondaryRatio: 20, accentRatio: 10, brightness: 1.0, flowSpeed: 1.0,
                                     beatSensitivity: 1.0, lowResponse: 1.0, tailLength: 0.55, transitionSeconds: 0.8, template: .techHouse)
        let bright = drive(red)
        Self.assertLegal(bright.frames, ledCount: 180)
        #expect(bright.eng.activeProfile.id == .custom)
        #expect(bright.eng.activeProfile.displayName == "Crimson Night")
        let st = Self.stats(bright.frames.last!)
        #expect(st.mean > 0.05)
        #expect(st.r > st.b * 2 && st.r > st.g * 2, "主色红 + 浅橙强调应红主导")

        var dim = red; dim.id = UUID(); dim.name = "Dim"; dim.brightness = 0.35
        let dimR = drive(dim)
        let brightMean = Self.avgMean(Array(bright.frames.suffix(60)))
        let dimMean = Self.avgMean(Array(dimR.frames.suffix(60)))
        #expect(dimMean < brightMean * 0.7, "亮度 35% 应明显暗于 100%（\(dimMean) vs \(brightMean)）")

        var fast = red; fast.id = UUID(); fast.name = "Fast"; fast.flowSpeed = 2.2
        let fastR = drive(fast)
        var dFlow: Float = 0
        for k in 0..<bright.frames.count { dFlow = max(dFlow, Self.maxPixelDelta(bright.frames[k], fastR.frames[k])) }
        #expect(dFlow > 0.01, "流速倍率应改变画面运动")
        #expect(fastR.eng.activeProfile.motion.flowSpeed > bright.eng.activeProfile.motion.flowSpeed * 2)

        var heavyBass = red; heavyBass.id = UUID(); heavyBass.name = "Bass"; heavyBass.lowResponse = 2.0
        let bassR = drive(heavyBass)
        var dMax: Float = 0
        for k in 0..<bright.frames.count {
            dMax = max(dMax, Self.maxPixelDelta(bright.frames[k], bassR.frames[k]))
        }
        #expect(dMax > 0.01, "低频响应倍率应改变渲染输出")

        var hotSens = red; hotSens.id = UUID(); hotSens.name = "Hot"; hotSens.beatSensitivity = 2.0
        let hotR = drive(hotSens)
        #expect(hotR.eng.activeProfile.sensitivityScale == 2.0)
        var dSens: Float = 0
        for k in 0..<bright.frames.count { dSens = max(dSens, Self.maxPixelDelta(bright.frames[k], hotR.frames[k])) }
        #expect(dSens > 0.005, "节拍灵敏度应改变渲染输出")

        var longTail = red; longTail.id = UUID(); longTail.name = "Tail"; longTail.tailLength = 1.0
        let tailR = drive(longTail)
        #expect(tailR.eng.activeProfile.motion.tailLength == 1.0)
        // 空自定义列表时仍能回退默认 Custom（不会崩溃）
        var empty = GenreEngineSettings(); empty.activeGenre = .custom
        let fallback = GenreEngine(ledCount: 64, settings: empty, redSettings: Self.defaultRed())
        var tf = 0.0
        let ff = Self.run(fallback, frames: 15, t: &tf) { Self.grooveInput($0) }
        #expect(fallback.activeProfile.id == .custom && ff.last!.count == 64)
    }

    // MARK: - 7. 持久化与兼容

    @Test("自定义 Profile 持久化：config.json 编码/解码/落盘 round trip，旧配置无 genre 字段兼容，损坏字段回退默认")
    func customPersistenceAndLegacyCompat() throws {
        var cfg = AppConfig()
        cfg.ledCount = 180
        var g = GenreEngineSettings()
        g.activeGenre = .custom
        g.autoLighting = true
        let a = CustomGenreProfile(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, name: "Crimson Night", primaryHex: 0xAA1428, secondaryHex: 0x4B0710, accentHex: 0xFF784C, primaryRatio: 50, secondaryRatio: 35, accentRatio: 15, brightness: 0.88, flowSpeed: 1.15, beatSensitivity: 1.2, lowResponse: 1.3, tailLength: 0.6, transitionSeconds: 0.9, template: .techHouse)
        let b = CustomGenreProfile(id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, name: "Latin Night", primaryHex: 0xF06B5A, secondaryHex: 0x57162D, accentHex: 0xFFC078, primaryRatio: 45, secondaryRatio: 35, accentRatio: 20, brightness: 0.95, flowSpeed: 1.35, beatSensitivity: 1.3, lowResponse: 1.5, tailLength: 0.5, transitionSeconds: 0.7, template: .reggaeton)
        let c = CustomGenreProfile(id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!, name: "Sunset Afro", template: .afrobeats)
        let d = CustomGenreProfile(id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!, name: "Deep Purple R&B", primaryHex: 0x2D2044, secondaryHex: 0x664A7B, accentHex: 0xE1B9AC, template: .rnb)
        g.customProfiles = [a, b, c, d]
        g.selectedCustomID = a.id
        cfg.genre = g

        // 编码 → 解码
        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(AppConfig.self, from: data)
        #expect(back == cfg)
        #expect(back.genre.customProfiles.map(\.name) == ["Crimson Night", "Latin Night", "Sunset Afro", "Deep Purple R&B"])
        #expect(back.genre.activeCustomProfile?.id == a.id)
        #expect(back.genre.customProfiles[3].template == .rnb)

        // 写入磁盘再读取
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("djle-genre-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url, options: .atomic)
        let loaded = try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: url))
        #expect(loaded.genre == g)
        #expect(loaded.genre.customProfiles[1].brightness == 0.95)

        // 旧配置（无 genre 字段）→ 默认 Tech House、Auto Lighting ON、无自定义
        var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        obj.removeValue(forKey: "genre")
        let oldData = try JSONSerialization.data(withJSONObject: obj)
        let old = try JSONDecoder().decode(AppConfig.self, from: oldData)
        #expect(old.genre == GenreEngineSettings())
        #expect(old.genre.activeGenre == .techHouse && old.genre.autoLighting == true)
        #expect(old.genre.customProfiles.isEmpty)

        // genre 字段类型损坏 → 整段回退默认，不影响其它配置
        obj["genre"] = "not-an-object"
        let brokenData = try JSONSerialization.data(withJSONObject: obj)
        let broken = try JSONDecoder().decode(AppConfig.self, from: brokenData)
        #expect(broken.genre == GenreEngineSettings())
        #expect(broken.ledCount == 180)

        // 极简 JSON
        let minimal = try JSONDecoder().decode(AppConfig.self, from: Data("{}".utf8))
        #expect(minimal.genre == GenreEngineSettings())

        // sanitized：去重 id、限制 24 个、钳制字段
        var dirty = GenreEngineSettings()
        var many: [CustomGenreProfile] = []
        for i in 0..<30 { var p = CustomGenreProfile(); p.name = "P\(i)"; p.brightness = 5; many.append(p) }
        dirty.customProfiles = [many[0], many[0]] + Array(many.dropFirst())
        dirty.selectedCustomID = UUID()
        let clean = dirty.sanitized()
        #expect(clean.customProfiles.count == CustomGenreProfile.maxProfiles)
        #expect(Set(clean.customProfiles.map(\.id)).count == clean.customProfiles.count)
        #expect(clean.customProfiles.allSatisfy { $0.brightness == 1.0 })
        #expect(clean.selectedCustomID == clean.customProfiles.first?.id, "选中的自定义不存在时应回退到第一个有效项")
        var cfgDirty = AppConfig()
        cfgDirty.genre = dirty
        #expect(cfgDirty.sanitized().genre.customProfiles.count == CustomGenreProfile.maxProfiles)
    }

    // MARK: - 8. 切换平滑与像素数量

    @Test("切换 Profile：立即换参数但平滑过渡（首帧不跳变、约 2 秒内收敛），不重置状态，可连续切 7 次")
    func profileSwitchIsSmoothAndStatePreserving() {
        let eng = Self.makeEngine(.techHouse)
        var t = 0.0
        _ = Self.run(eng, frames: 45, t: &t) { Self.input(t: $0, section: .idle, silent: true) }
        let grooveA = Self.run(eng, frames: 190, t: &t) { Self.grooveInput($0) }
        #expect(eng.state == .groove)
        let before = grooveA.last!
        let meanBefore = Self.stats(before).mean

        // 切到 R&B：首帧变化有界（不是整条灯带瞬间变色）
        eng.settings.activeGenre = .rnb
        t += Self.dt
        let first = eng.render(Self.grooveInput(t))
        #expect(eng.activeProfile.id == .rnb)
        #expect(eng.profileSwitchCount == 1)
        #expect(eng.state == .groove, "切换风格不应让状态机回到 IDLE")
        let firstDiff = Self.frameDiff(before, first)
        #expect(firstDiff < 0.12, "首帧只应开始过渡（差异 \(firstDiff)）")

        // 过渡进行中：2 秒后基本收敛到 R&B 的稳态颜色
        let after = Self.run(eng, frames: 75, t: &t) { Self.grooveInput($0) }
        Self.assertLegal([first] + after, ledCount: 180)
        let settled = after.last!
        let settledStats = Self.stats(settled)
        #expect(settledStats.b > settledStats.g, "收敛后应为 R&B 紫系（b>g）")
        #expect(settledStats.mean < meanBefore, "R&B 应比 Tech House 温柔")
        #expect(Self.frameDiff(after[after.count - 2], settled) < 0.03, "过渡结束应稳定")

        // 连续切到所有内置 + 自定义，不重置 elapsed / state，每次只增加切换计数
        let stateChangesBefore = eng.stateChangeCount
        for id in [GenreID.reggaeton, .hipHop, .afrobeats, .amapiano, .edmPop] {
            eng.settings.activeGenre = id
            _ = Self.run(eng, frames: 6, t: &t) { Self.grooveInput($0) }
            #expect(eng.state == .groove, "连续切换 \(id.rawValue) 后仍应保持 GROOVE")
        }
        #expect(eng.stateChangeCount == stateChangesBefore, "仅切风格不应触发状态切换")
        // 最后切回 Tech House 内置路径（旧 RED 引擎继续工作），仍为运行态
        eng.settings.activeGenre = .techHouse
        _ = Self.run(eng, frames: 12, t: &t) { Self.grooveInput($0) }
        #expect(eng.state != .idle)
        #expect(eng.legacyActiveScene != nil)
        #expect(eng.profileSwitchCount == 7)
        // 同风格重复赋值不触发过渡
        eng.settings.activeGenre = .techHouse
        #expect(eng.profileSwitchCount == 7)

        // 修改自定义 Profile 内容后 settings 赋值会触发一次平滑重混合
        var cfg = GenreEngineSettings()
        let cid = UUID()
        var c = CustomGenreProfile(id: cid, name: "Deep Purple R&B", primaryHex: 0x2D2044, secondaryHex: 0x664A7B, accentHex: 0xE1B9AC, template: .rnb)
        cfg.activeGenre = .custom
        cfg.customProfiles = [c]
        cfg.selectedCustomID = cid
        let ce = GenreEngine(ledCount: 120, settings: cfg, redSettings: Self.defaultRed())
        var tc = 0.0
        _ = Self.run(ce, frames: 45, t: &tc) { Self.input(t: $0, section: .idle, silent: true) }
        _ = Self.run(ce, frames: 60, t: &tc) { Self.grooveInput($0) }
        c.brightness = 0.5
        ce.settings.customProfiles = [c]
        let prevFrame = ce.render(Self.grooveInput(tc + Self.dt))
        #expect(ce.profileSwitchCount == 1)
        #expect(ce.activeProfile.brightnessTrim == 0.5)
        #expect(ce.state == .groove)
        _ = prevFrame
    }

    @Test("像素数量跟随 WLED 配置：180 / 240 / 300 与 resize，帧长严格一致")
    func pixelCountsFollowConfig() {
        for n in [180, 240, 300] {
            let eng = Self.makeEngine(.afrobeats, ledCount: n)
            var t = 0.0
            let frames = Self.run(eng, frames: 40, t: &t) { Self.grooveInput($0) }
            Self.assertLegal(frames, ledCount: n)
            #expect(frames.last!.count == n)
        }
        let eng = Self.makeEngine(.edmPop, ledCount: 180)
        var t = 0.0
        _ = Self.run(eng, frames: 30, t: &t) { Self.grooveInput($0) }
        eng.resize(ledCount: 300)
        #expect(eng.ledCount == 300)
        t += Self.dt
        let f300 = eng.render(Self.grooveInput(t))
        #expect(f300.count == 300)
        eng.resize(ledCount: 0)
        #expect(eng.ledCount >= 1)
        t += Self.dt
        #expect(eng.render(Self.grooveInput(t)).count == eng.ledCount)
    }

    @Test("预览帧：48 像素、确定性、非空、七个风格预览两两不同")
    func previewFrameDeterministicAndDistinct() {
        var frames: [GenreID: [RGB]] = [:]
        for id in GenreID.builtIns {
            let p = GenreProfiles.builtIn(id)
            let a = GenreEngine.previewFrame(p, time: 0.13, ledCount: 48)
            let b = GenreEngine.previewFrame(p, time: 0.13, ledCount: 48)
            #expect(a.count == 48)
            #expect(a == b, "\(id.rawValue) 预览同时间应完全确定")
            let st = Self.stats(a)
            #expect(st.mean > 0.02 && st.peak <= 0.921, "\(id.rawValue) 预览非空且合法")
            frames[id] = a
            // 不同时间应产生运动
            let c = GenreEngine.previewFrame(p, time: 0.37, ledCount: 48)
            #expect(Self.frameDiff(a, c) > 0.002, "\(id.rawValue) 预览应随时间变化")
        }
        let ids = GenreID.builtIns
        for i in 0..<ids.count {
            for j in (i + 1)..<ids.count {
                #expect(Self.frameDiff(frames[ids[i]]!, frames[ids[j]]!) > 0.02, "预览 \(ids[i].rawValue) vs \(ids[j].rawValue) 应不同")
            }
        }
    }

    // MARK: - 9. 端到端：合成结构轨 → DSP → 段落 → GenreEngine

    @Test("端到端模拟：合成结构轨（Groove→Build→Drop→Break→静音）驱动 R&B 与 Tech House，经历多状态且输出合法")
    func endToEndStructuredTrack() {
        let sr = 48000.0
        let hop = 512
        let hopDur = Double(hop) / sr
        let (samples, _) = SynthSignals.structuredTrack(sampleRate: sr)
        let sa = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop, noiseFloorDB: -65, silenceThresholdDB: -45)
        let bt = BeatTracker(sampleRate: sr, hopSize: hop)
        let sd = SectionDetector(sampleRate: sr, hopSize: hop, silenceThresholdDB: -45)
        var feats: [AudioFeatures] = []
        var beats: [BeatState] = []
        var secs: [SectionState] = []
        var idx = 0
        let chunk = Int(sr)
        while idx < samples.count {
            let end = min(idx + chunk, samples.count)
            for f in sa.ingest(Array(samples[idx..<end])) {
                _ = bt.process(f)
                let st = sd.process(f, beat: bt.state)
                feats.append(f); beats.append(bt.state); secs.append(st)
            }
            idx = end
        }
        #expect(feats.count > 3000)
        let duration = Double(samples.count) / sr
        let frames = Int(duration * 30.0)

        for id in [GenreID.rnb, .techHouse] {
            let eng = Self.makeEngine(id)
            let red = Self.defaultRed()
            var visited = Set<GenreState>()
            var maxPeak: Float = 0
            var illegal = 0
            var frame = 0
            while frame < frames {
                let t = Double(frame) / 30.0
                let hi = min(Int(t / hopDur), feats.count - 1)
                let input = RenderInput(time: t, dt: Float(Self.dt), features: feats[hi], beat: beats[hi], section: secs[hi])
                let out = eng.render(input)
                visited.insert(eng.state)
                if out.count != 180 { illegal += 1 }
                for c in out {
                    if !(c.r.isFinite && c.g.isFinite && c.b.isFinite) || c.r < 0 || c.g < 0 || c.b < 0 || max(c.r, max(c.g, c.b)) > 0.921 { illegal += 1 }
                    maxPeak = max(maxPeak, max(c.r, max(c.g, c.b)))
                }
                frame += 1
            }
            #expect(illegal == 0, "\(id.rawValue) 端到端输出应全部合法")
            #expect(maxPeak <= 0.921 && maxPeak > 0.4, "\(id.rawValue) 应有正常亮度峰值（\(maxPeak)）")
            #expect(visited.contains(.idle), "\(id.rawValue) 应经历静音 IDLE")
            #expect(visited.contains(.groove), "\(id.rawValue) 应经历 GROOVE")
            #expect(visited.contains(.dropImpact), "\(id.rawValue) 应经历 DROP/IMPACT")
            #expect(visited.count >= 3 && eng.stateChangeCount >= 3)
            #expect(eng.dropCount >= 1, "\(id.rawValue) 结构轨 Drop 应触发至少一次")
            #expect(red.masterBrightness == 0.85)
        }
    }
}
