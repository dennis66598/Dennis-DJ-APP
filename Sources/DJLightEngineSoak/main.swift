import Foundation
import Darwin
import DJLightEngineCore

// DJ Light Engine 2.0 — GENRE LIGHTING 长稳 Soak 测试
// 无实体灯带条件下的端到端模拟：合成音乐 → SpectrumAnalyzer → BeatTracker → SectionDetector
// → GenreEngine（统一四状态机 + 7 个内置 Profile + 1 个自定义 Profile，每 60 秒平滑切换一次）
// → PowerLimiter → DDPProtocol.encode，全程按 30 FPS 实时节拍运行。
// 用法：DJLightEngineSoak [--seconds 1830] [--out <report.json>] [--segment 60]

func argValue(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let totalSeconds = Double(argValue("--seconds") ?? "1800") ?? 1800
let outPath = argValue("--out") ?? (FileManager.default.currentDirectoryPath + "/soak_report.json")
let segmentSeconds = Double(argValue("--segment") ?? "60") ?? 60
let sampleRate = 48000.0
let hop = 512
let hopDur = Double(hop) / sampleRate
let frameDt = 1.0 / 30.0

// MARK: - 输入素材：40 秒结构轨（groove → build up → drop → break → 静音），循环播放
let track = SynthSignals.structuredTrack(sampleRate: sampleRate)
let samples = track.samples
let trackLength = samples.count
let trackDuration = Double(trackLength) / sampleRate

// MARK: - 配置：默认 Tech House（Auto Lighting ON）+ 一个自定义 Profile（模板 Afrobeats）
var cfg = AppConfig()
cfg.ledCount = 180
cfg.genre.autoLighting = true
cfg.genre.activeGenre = .techHouse
let customProfile = CustomGenreProfile(
    name: "Sunset Afro",
    primaryHex: 0xF49A43, secondaryHex: 0xD94F37, accentHex: 0xFFD36E,
    primaryRatio: 45, secondaryRatio: 35, accentRatio: 20,
    brightness: 0.95, flowSpeed: 1.2, beatSensitivity: 1.1,
    lowResponse: 1.25, tailLength: 0.62, transitionSeconds: 1.0,
    template: .afrobeats
)
cfg.genre.customProfiles = [customProfile]
cfg.genre.selectedCustomID = customProfile.id

let rotation: [GenreID] = [.techHouse, .reggaeton, .hipHop, .afrobeats, .amapiano, .rnb, .edmPop, .custom]
var rotationIndex = 0
var nextRotationAt = segmentSeconds

// MARK: - 管线
let analyzer = SpectrumAnalyzer(sampleRate: sampleRate, fftSize: 2048, hopSize: hop)
let beatTracker = BeatTracker(sampleRate: sampleRate, hopSize: hop)
let sectionDetector = SectionDetector(sampleRate: sampleRate, hopSize: hop)
let engine = GenreEngine(ledCount: cfg.ledCount, settings: cfg.genre, redSettings: cfg.red)

var features = AudioFeatures()
var beat = BeatState()
var section = SectionState()

// MARK: - 统计
let startWall = Date()
let startNs = DispatchTime.now().uptimeNanoseconds
var simTime = 0.0
var audioClock = 0.0
var processedHops = 0
var sampleCursor = 0
var frameCount = 0
var ddpPackets = 0
var ddpBytes = 0
var ddpMismatch = 0
var outOfRange = 0
var frameMsSamples: [Double] = []
var frameMsSum = 0.0
var frameMsMax = 0.0
var genreTime: [String: Double] = [:]
var stateTime: [String: Double] = [:]
var genreBrightnessSum: [String: Double] = [:]
var genreBrightnessCount: [String: Int] = [:]
var genrePeak: [String: Double] = [:]
var stateTransitions: [[String: Any]] = []
var lastProfileName = ""
var lastGenreState: GenreState = .idle
var standbyEntries = 0
var profileSwitchEvents = 0
var baselineBrightnessSum = 0.0
var peakBrightnessSum = 0.0
var maxPixelValue = 0.0
var darknessFrames = 0
var pixelCountSwitches: [[String: Any]] = []

var rssSamples: [(t: Double, mb: Double)] = []
var lastRSSSample = -10.0
var minSecondFPS = Double.infinity
var maxSecondFPS = 0.0
var curSecondFrames = 0
var curSecond = 0

func residentMB() -> Double {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    guard kr == KERN_SUCCESS else { return 0 }
    return Double(info.resident_size) / (1024 * 1024)
}

func isoNow() -> String {
    ISO8601DateFormatter().string(from: Date())
}

func writeReport(completed: Bool, elapsed: Double) {
    let sortedMs = frameMsSamples.sorted()
    func pct(_ p: Double) -> Double {
        guard !sortedMs.isEmpty else { return 0 }
        let i = min(sortedMs.count - 1, max(0, Int(Double(sortedMs.count - 1) * p)))
        return sortedMs[i]
    }
    let rssStart = rssSamples.first?.mb ?? residentMB()
    let rssEnd = residentMB()
    let rssPeak = rssSamples.map { $0.mb }.max() ?? rssEnd
    var genreMean: [String: Double] = [:]
    for (k, sum) in genreBrightnessSum {
        genreMean[k] = sum / Double(max(genreBrightnessCount[k] ?? 1, 1))
    }
    let report: [String: Any] = [
        "completed": completed,
        "mode": "SIMULATION (无实体灯带，合成音频驱动同一套 Core 管线；不是真实硬件测试)",
        "version": "2.0 Genre Lighting",
        "startedAt": ISO8601DateFormatter().string(from: startWall),
        "updatedAt": isoNow(),
        "plannedSeconds": totalSeconds,
        "elapsedSeconds": elapsed,
        "segmentSeconds": segmentSeconds,
        "trackDurationSeconds": trackDuration,
        "simSeconds": simTime,
        "frames": frameCount,
        "audioHops": processedHops,
        "ddpPackets": ddpPackets,
        "ddpBytes": ddpBytes,
        "ddpPacketShapeMismatch": ddpMismatch,
        "outOfRangeChannels": outOfRange,
        "darknessFrames": darknessFrames,
        "avgFrameMs": sortedMs.isEmpty ? 0 : frameMsSum / Double(sortedMs.count),
        "p95FrameMs": pct(0.95),
        "p99FrameMs": pct(0.99),
        "maxFrameMs": frameMsMax,
        "avgFPS": elapsed > 0 ? Double(frameCount) / elapsed : 0,
        "minSecondFPS": minSecondFPS.isFinite ? minSecondFPS : 0,
        "maxSecondFPS": maxSecondFPS,
        "rssStartMB": rssStart,
        "rssEndMB": rssEnd,
        "rssPeakMB": rssPeak,
        "rssGrowthMB": rssEnd - rssStart,
        "rssTrace": rssSamples.map { ["t": $0.t, "mb": $0.mb] },
        "genresRotated": rotation.map(\.displayName),
        "genresTested": engine.profileSwitchCount + 1,
        "profileSwitchCount": engine.profileSwitchCount,
        "profileSwitchEvents": profileSwitchEvents,
        "stateChangeCount": engine.stateChangeCount,
        "dropTriggerCount": engine.dropCount,
        "flashSuppressedCount": engine.flashSuppressedCount,
        "standbyEntries": standbyEntries,
        "genreTimeSeconds": genreTime,
        "stateTimeSeconds": stateTime,
        "genreMeanBrightness": genreMean,
        "genrePeakPixel": genrePeak,
        "stateTransitionCount": stateTransitions.count,
        "stateTransitions": stateTransitions,
        "meanFrameBrightness": frameCount > 0 ? baselineBrightnessSum / Double(frameCount) : 0,
        "meanPeakBrightness": frameCount > 0 ? peakBrightnessSum / Double(frameCount) : 0,
        "maxPixelValue": maxPixelValue,
        "ledCountSwitches": pixelCountSwitches,
        "activeGenre": engine.activeProfile.displayName,
        "activeGenreID": engine.activeProfile.id.rawValue,
        "activeState": engine.state.rawValue,
        "activeStateDetail": engine.stateDetail
    ]
    if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: outPath), options: .atomic)
    }
}

print("SOAK 2.0 start: planned=\(Int(totalSeconds))s segment=\(Int(segmentSeconds))s track=\(String(format: "%.1f", trackDuration))s rotation=\(rotation.map(\.displayName).joined(separator: " → ")) out=\(outPath)")
fflush(stdout)

var nextFrameNs = startNs
var lastProgressPrint = -30.0
var lastReportWrite = -15.0

while true {
    let nowNs = DispatchTime.now().uptimeNanoseconds
    let elapsed = Double(nowNs - startNs) / 1e9
    if elapsed >= totalSeconds { break }

    // ---- 音频：按模拟时间消费 hop ----
    audioClock = simTime
    while Double(processedHops + 1) * hopDur <= audioClock + frameDt {
        var slice = [Float](repeating: 0, count: hop)
        for i in 0..<hop {
            slice[i] = samples[sampleCursor]
            sampleCursor += 1
            if sampleCursor >= trackLength { sampleCursor = 0 }
        }
        let feats = analyzer.ingest(slice)
        for f in feats {
            features = f
            beat = beatTracker.process(f)
            section = sectionDetector.process(f, beat: beat)
        }
        processedHops += 1
    }

    // ---- 风格轮换（不重置引擎、不重连音频：直接改 settings，由 GenreEngine 平滑混合）----
    if simTime >= nextRotationAt {
        while nextRotationAt <= simTime { nextRotationAt += segmentSeconds }
        rotationIndex = (rotationIndex + 1) % rotation.count
        let next = rotation[rotationIndex]
        if next == .custom {
            cfg.genre.selectedCustomID = customProfile.id
        }
        cfg.genre.activeGenre = next
        let before = engine.profileSwitchCount
        engine.settings = cfg.genre
        if engine.profileSwitchCount > before {
            profileSwitchEvents += 1
            stateTransitions.append([
                "t": Double(String(format: "%.2f", simTime)) ?? simTime,
                "event": "profile",
                "genre": engine.activeProfile.displayName,
                "state": engine.state.rawValue
            ])
        }
    }

    // ---- 像素渲染 + 限流 + DDP 编码（单帧耗时计时）----
    let f0 = DispatchTime.now().uptimeNanoseconds
    let input = RenderInput(time: simTime, dt: Float(frameDt), features: features, beat: beat, section: section)
    var frame = engine.render(input)
    _ = PowerLimiter.apply(to: &frame, config: cfg)
    let (packets, _) = DDPProtocol.encode(frame: frame, sequence: UInt8(frameCount & 0xFF))
    let f1 = DispatchTime.now().uptimeNanoseconds
    let ms = Double(f1 - f0) / 1e6
    frameMsSamples.append(ms)
    frameMsSum += ms
    if ms > frameMsMax { frameMsMax = ms }

    // DDP 报文形状校验（header + 3 bytes/像素）
    let expectedPackets = (cfg.ledCount + DDPProtocol.pixelsPerPacket - 1) / DDPProtocol.pixelsPerPacket
    if packets.count != expectedPackets { ddpMismatch += 1 }
    for p in packets {
        ddpPackets += 1
        ddpBytes += p.count
        if p.count < 10 || p[0] != 0x40 { ddpMismatch += 1 }
    }

    // 像素合法性 + 亮度统计
    var frameSum: Double = 0
    var framePeak: Float = 0
    for c in frame {
        if !(c.r.isFinite && c.g.isFinite && c.b.isFinite) || c.r < -1e-6 || c.g < -1e-6 || c.b < -1e-6 || c.r > 1.000001 || c.g > 1.000001 || c.b > 1.000001 {
            outOfRange += 1
        }
        let m = max(c.r, max(c.g, c.b))
        frameSum += Double(m)
        if m > framePeak { framePeak = m }
    }
    let mean = frame.count > 0 ? frameSum / Double(frame.count) : 0
    baselineBrightnessSum += mean
    peakBrightnessSum += Double(framePeak)
    if Double(framePeak) > maxPixelValue { maxPixelValue = Double(framePeak) }
    if mean < 1e-4 { darknessFrames += 1 }

    // Profile / 四状态统计
    let profile = engine.activeProfile
    let genreName = profile.id == .custom && profile.customProfileID != nil ? "CUSTOM · \(profile.displayName)" : profile.id.displayName
    let st = engine.state
    genreTime[genreName, default: 0] += frameDt
    stateTime[st.rawValue, default: 0] += frameDt
    genreBrightnessSum[genreName, default: 0] += mean
    genreBrightnessCount[genreName, default: 0] += 1
    genrePeak[genreName] = max(genrePeak[genreName] ?? 0, Double(framePeak))
    if genreName != lastProfileName {
        lastProfileName = genreName
    }
    if st != lastGenreState {
        if st == .idle { standbyEntries += 1 }
        if stateTransitions.count < 2500 {
            stateTransitions.append([
                "t": Double(String(format: "%.2f", simTime)) ?? simTime,
                "event": "state",
                "genre": genreName,
                "state": st.rawValue,
                "detail": engine.stateDetail
            ])
        }
        lastGenreState = st
    }
    frameCount += 1
    simTime += frameDt

    // ---- 灯珠数量分段切换：180 → 240 → 300 ----
    let frac = simTime / totalSeconds
    if frac >= 0.34 && cfg.ledCount == 180 {
        cfg.ledCount = 240
        engine.resize(ledCount: 240)
        pixelCountSwitches.append(["t": simTime, "ledCount": 240])
    } else if frac >= 0.67 && cfg.ledCount == 240 {
        cfg.ledCount = 300
        engine.resize(ledCount: 300)
        pixelCountSwitches.append(["t": simTime, "ledCount": 300])
    }

    // ---- 每秒 FPS 统计 ----
    let sec = Int(simTime)
    if sec != curSecond {
        if curSecondFrames > 0 {
            minSecondFPS = min(minSecondFPS, Double(curSecondFrames))
            maxSecondFPS = max(maxSecondFPS, Double(curSecondFrames))
        }
        curSecond = sec
        curSecondFrames = 0
    }
    curSecondFrames += 1

    // ---- RSS 采样 每 5 秒 ----
    if simTime - lastRSSSample >= 5 {
        lastRSSSample = simTime
        rssSamples.append((t: simTime, mb: residentMB()))
    }

    // ---- 定期写报告 & 打印 ----
    if elapsed - lastReportWrite >= 15 {
        lastReportWrite = elapsed
        writeReport(completed: false, elapsed: elapsed)
    }
    if elapsed - lastProgressPrint >= 30 {
        lastProgressPrint = elapsed
        let rss = residentMB()
        print(String(format: "[%5.0fs/%5.0fs] genre=%@ state=%@(%@) frames=%d avgFPS=%.1f rss=%.1fMB drops=%d stateChanges=%d profileSwitches=%d led=%d",
                     elapsed, totalSeconds, genreName, st.displayName, engine.stateDetail, frameCount,
                     Double(frameCount) / max(elapsed, 0.001), rss,
                     engine.dropCount, engine.stateChangeCount, engine.profileSwitchCount, engine.ledCount))
        fflush(stdout)
    }

    // ---- 30 FPS 节拍 ----
    nextFrameNs += UInt64(frameDt * 1e9)
    let after = DispatchTime.now().uptimeNanoseconds
    if after < nextFrameNs {
        let sleepNs = nextFrameNs - after
        if sleepNs > 1_000_000 {
            usleep(UInt32(sleepNs / 1000))
        }
    } else if after > nextFrameNs + UInt64(0.25 * 1e9) {
        // 落后超过 250ms 则重置节拍，避免长时间追赶
        nextFrameNs = after
    }
}

let elapsed = Double(DispatchTime.now().uptimeNanoseconds - startNs) / 1e9
writeReport(completed: true, elapsed: elapsed)
print(String(format: "SOAK 2.0 done: %.1fs frames=%d avgFPS=%.2f drops=%d stateChanges=%d profileSwitches=%d rssEnd=%.1fMB -> %@",
             elapsed, frameCount, Double(frameCount) / max(elapsed, 0.001),
             engine.dropCount, engine.stateChangeCount, engine.profileSwitchCount, residentMB(), outPath))
