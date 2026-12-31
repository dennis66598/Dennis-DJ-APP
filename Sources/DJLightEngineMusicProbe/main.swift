import Foundation
import DJLightEngineCore

// DJ Light Engine 2.0 — 本地真实曲目离线测试（Music Test，不走实时音频采集）
// 读取已合法持有的本地 WAV（PCM16 / Float32），用与 App 相同的 Core 管线：
// SpectrumAnalyzer → BeatTracker → SectionDetector → GenreEngine（7 内置 + 1 自定义），
// 按 30 FPS 模拟节拍逐帧渲染，统计每种风格的状态分布、Drop 次数、亮度、色彩与帧差。
// 用法：DJLightEngineMusicProbe <wav> [<wav> ...] [--out report.json] [--max-seconds 180]

func argValue(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let allArgs = CommandLine.arguments
let outPath = argValue("--out") ?? "music_probe.json"
let maxSeconds = Double(argValue("--max-seconds") ?? "180") ?? 180
let wavPaths: [String] = {
    var out: [String] = []
    var i = 1
    while i < allArgs.count {
        let a = allArgs[i]
        if a == "--out" || a == "--max-seconds" { i += 2; continue }
        if a.hasPrefix("--") { i += 1; continue }
        out.append(a); i += 1
    }
    return out
}()

struct WavData {
    var sampleRate: Double
    var samples: [Float]
    var channels: Int
    var bits: Int
}

func readWAV(_ path: String) throws -> WavData {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    func u16(_ o: Int) -> Int { Int(data[o]) | (Int(data[o + 1]) << 8) }
    func u32(_ o: Int) -> Int { Int(data[o]) | (Int(data[o + 1]) << 8) | (Int(data[o + 2]) << 16) | (Int(data[o + 3]) << 24) }
    guard data.count > 44, String(bytes: data[0..<4], encoding: .ascii) == "RIFF", String(bytes: data[8..<12], encoding: .ascii) == "WAVE" else {
        throw NSError(domain: "wav", code: 1, userInfo: [NSLocalizedDescriptionKey: "不是有效的 RIFF/WAVE 文件: \(path)"])
    }
    var off = 12
    var fmtTag = 0, channels = 1, sampleRate = 48000, bits = 16, dataStart = -1, dataLen = 0
    while off + 8 <= data.count {
        let id = String(bytes: data[off..<(off + 4)], encoding: .ascii) ?? ""
        let size = u32(off + 4)
        let body = off + 8
        if id == "fmt " {
            fmtTag = u16(body)
            channels = u16(body + 2)
            sampleRate = u32(body + 4)
            bits = u16(body + 14)
            if fmtTag == 0xFFFE, size >= 26 { fmtTag = u16(body + 24) } // WAVE_FORMAT_EXTENSIBLE 子格式
        } else if id == "data" {
            dataStart = body
            dataLen = min(size, data.count - body)
            break
        }
        off = body + size + (size % 2)
    }
    guard dataStart >= 0, channels > 0 else {
        throw NSError(domain: "wav", code: 2, userInfo: [NSLocalizedDescriptionKey: "WAV 缺少 data/fmt 块: \(path)"])
    }
    let bytesPerSample = bits / 8
    let frames = dataLen / (bytesPerSample * channels)
    var mono = [Float](repeating: 0, count: frames)
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
        let base = dataStart
        for i in 0..<frames {
            var acc: Float = 0
            for c in 0..<channels {
                let o = base + (i * channels + c) * bytesPerSample
                if fmtTag == 3 && bits == 32 {
                    let v = raw.loadUnaligned(fromByteOffset: o, as: Float32.self)
                    acc += v
                } else if bits == 16 {
                    let v = raw.loadUnaligned(fromByteOffset: o, as: Int16.self)
                    acc += Float(v) / 32768.0
                } else if bits == 32 {
                    let v = raw.loadUnaligned(fromByteOffset: o, as: Int32.self)
                    acc += Float(v) / 2147483648.0
                } else if bits == 8 {
                    acc += (Float(raw[o]) - 128) / 128.0
                }
            }
            mono[i] = acc / Float(channels)
        }
    }
    return WavData(sampleRate: Double(sampleRate), samples: mono, channels: channels, bits: bits)
}

struct ProfileResult {
    var stateSeconds: [String: Double] = [:]
    var drops = 0
    var stateChanges = 0
    var brightnessSum = 0.0
    var peak = 0.0
    var r = 0.0, g = 0.0, b = 0.0
    var deltaSum = 0.0
    var frames = 0
    var illegal = 0
}

let hop = 512
let customProfile = CustomGenreProfile(
    name: "Sunset Afro",
    primaryHex: 0xF49A43, secondaryHex: 0xD94F37, accentHex: 0xFFD36E,
    primaryRatio: 45, secondaryRatio: 35, accentRatio: 20,
    brightness: 0.95, flowSpeed: 1.2, beatSensitivity: 1.1,
    lowResponse: 1.25, tailLength: 0.62, transitionSeconds: 1.0,
    template: .afrobeats
)

var reportTracks: [[String: Any]] = []

for wavPath in wavPaths {
    let wav: WavData
    do { wav = try readWAV(wavPath) } catch {
        print("跳过 \(wavPath)：\(error.localizedDescription)"); continue
    }
    let sr = wav.sampleRate
    let hopDur = Double(hop) / sr
    let fullDuration = Double(wav.samples.count) / sr
    let analyzedDuration = min(fullDuration, maxSeconds)
    let maxSamples = min(wav.samples.count, Int(analyzedDuration * sr))
    let name = (wavPath as NSString).lastPathComponent

    let analyzer = SpectrumAnalyzer(sampleRate: sr, fftSize: 2048, hopSize: hop, noiseFloorDB: -65, silenceThresholdDB: -45)
    let beatTracker = BeatTracker(sampleRate: sr, hopSize: hop)
    let sectionDetector = SectionDetector(sampleRate: sr, hopSize: hop, silenceThresholdDB: -45)
    var feats: [AudioFeatures] = []
    var beats: [BeatState] = []
    var secs: [SectionState] = []
    var idx = 0
    let chunk = Int(sr)
    while idx < maxSamples {
        let end = min(idx + chunk, maxSamples)
        let slice = Array(wav.samples[idx..<end])
        for f in analyzer.ingest(slice) {
            let b = beatTracker.process(f)
            let s = sectionDetector.process(f, beat: b)
            feats.append(f); beats.append(b); secs.append(s)
        }
        idx = end
    }
    let lockedBPMs = beats.compactMap { $0.locked && $0.bpm > 40 ? $0.bpm : nil }
    let bpmMean = lockedBPMs.isEmpty ? 0 : lockedBPMs.reduce(0, +) / Double(lockedBPMs.count)
    let frames = Int(analyzedDuration * 30.0)
    print(String(format: "TRACK %@: %.1fs (全曲 %.1fs) sr=%.0f hops=%d frames=%d BPM(锁定均值)=%.1f",
                 name, analyzedDuration, fullDuration, sr, feats.count, frames, bpmMean))
    fflush(stdout)

    var profileOutputs: [[String: Any]] = []
    for id in GenreID.builtIns + [.custom] {
        var cfg = GenreEngineSettings()
        cfg.activeGenre = id
        cfg.autoLighting = true
        cfg.customProfiles = [customProfile]
        cfg.selectedCustomID = customProfile.id
        var red = RedEngineSettings()
        red.masterBrightness = 0.85
        let eng = GenreEngine(ledCount: 180, settings: cfg, redSettings: red)
        var res = ProfileResult()
        var prev: [RGB]? = nil
        var frame = 0
        while frame < frames {
            let t = Double(frame) / 30.0
            let hi = min(Int(t / hopDur), feats.count - 1)
            let input = RenderInput(time: t, dt: Float(1.0 / 30.0), features: feats[hi], beat: beats[hi], section: secs[hi])
            let out = eng.render(input)
            res.frames += 1
            res.stateSeconds[eng.state.rawValue, default: 0] += 1.0 / 30.0
            var sum = 0.0, pk: Float = 0
            for c in out {
                if !(c.r.isFinite && c.g.isFinite && c.b.isFinite) || c.r < 0 || c.g < 0 || c.b < 0 || max(c.r, max(c.g, c.b)) > 0.921 { res.illegal += 1 }
                let m = max(c.r, max(c.g, c.b))
                sum += Double(m); pk = max(pk, m)
                res.r += Double(c.r); res.g += Double(c.g); res.b += Double(c.b)
            }
            res.brightnessSum += sum / Double(out.count)
            res.peak = max(res.peak, Double(pk))
            if let p = prev {
                var d = 0.0
                for k in 0..<min(out.count, p.count) {
                    d += Double(abs(max(out[k].r, max(out[k].g, out[k].b)) - max(p[k].r, max(p[k].g, p[k].b))))
                }
                res.deltaSum += d / Double(out.count)
            }
            prev = out
            frame += 1
        }
        res.drops = eng.dropCount
        res.stateChanges = eng.stateChangeCount
        let n = Double(res.frames * 180)
        let label = id == .custom ? "CUSTOM · \(customProfile.name)" : id.displayName
        let dict: [String: Any] = [
            "profile": label,
            "frames": res.frames,
            "illegalChannels": res.illegal,
            "dropCount": res.drops,
            "stateChangeCount": res.stateChanges,
            "stateSeconds": res.stateSeconds,
            "meanBrightness": res.brightnessSum / Double(max(res.frames, 1)),
            "peakBrightness": res.peak,
            "meanRGB": [res.r / n, res.g / n, res.b / n],
            "meanFrameDelta": res.deltaSum / Double(max(res.frames - 1, 1))
        ]
        profileOutputs.append(dict)
        let gState = res.stateSeconds.filter { $0.value > 0.5 }.sorted { $0.value > $1.value }.map { "\($0.key)=\(String(format: "%.0fs", $0.value))" }.joined(separator: ",")
        print(String(format: "  %-22@ mean=%.3f peak=%.3f rgb=%.2f/%.2f/%.2f dlt=%.4f drops=%d states[%@]",
                     label, res.brightnessSum / Double(max(res.frames, 1)), res.peak, res.r / n, res.g / n, res.b / n,
                     res.deltaSum / Double(max(res.frames - 1, 1)), res.drops, gState))
        fflush(stdout)
    }
    reportTracks.append([
        "track": name,
        "path": wavPath,
        "sampleRate": sr,
        "channels": wav.channels,
        "bits": wav.bits,
        "fullDurationSeconds": fullDuration,
        "analyzedSeconds": analyzedDuration,
        "bpmMeanLocked": bpmMean,
        "profiles": profileOutputs
    ])
}

let report: [String: Any] = [
    "mode": "MUSIC TEST (本地真实曲目离线解码，非 Rekordbox 实时采集、非硬件测试)",
    "generatedAt": ISO8601DateFormatter().string(from: Date()),
    "maxSecondsPerTrack": maxSeconds,
    "ledCount": 180,
    "tracks": reportTracks
]
if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
    try? data.write(to: URL(fileURLWithPath: outPath), options: .atomic)
}
print("MUSIC PROBE done -> \(outPath)")
