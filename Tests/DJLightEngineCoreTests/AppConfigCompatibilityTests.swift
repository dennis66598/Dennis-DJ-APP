import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("AppConfig 兼容解码与 RED 参数持久化")
struct AppConfigCompatibilityTests {

    /// 旧版 config.json 的典型内容：没有 red 字段，fps 是 60，scene 保留用户调过的强度。
    static let legacyJSON = """
    {
      "wledHost": "192.168.1.50",
      "wledPort": 4048,
      "wledVerified": true,
      "wledDeviceName": "WLED-Strip",
      "ledCount": 240,
      "ledsPerMeter": 60,
      "maxSupportedLEDs": 300,
      "psuRatedWatts": 138,
      "psuRatedAmps": 11.5,
      "psuVoltage": 12,
      "psuReservePercent": 80,
      "milliampsPerChannel": 15,
      "fps": 60,
      "captureMode": "screenCaptureKit",
      "loopbackDeviceUID": "",
      "rekordboxBundleID": "com.pioneerdj.rekordboxdj",
      "autoMonitor": true,
      "launchAtLogin": false,
      "noiseFloorDB": -65,
      "silenceThresholdDB": -45,
      "scene": {
        "masterBrightness": 0.85,
        "ambientIntensity": 1.00753,
        "grooveIntensity": 1.0,
        "buildUpIntensity": 1.0,
        "dropIntensity": 1.1418717,
        "breakIntensity": 1.0,
        "transitionIntensity": 1.0
      }
    }
    """

    @Test("旧配置无 red 字段：原有字段全部保留，red 按默认补齐，fps=60 不被改写")
    func legacyConfigPreserved() throws {
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data(Self.legacyJSON.utf8))
        // 原有配置逐项保留
        #expect(cfg.wledHost == "192.168.1.50")
        #expect(cfg.wledPort == 4048)
        #expect(cfg.wledVerified == true)
        #expect(cfg.wledDeviceName == "WLED-Strip")
        #expect(cfg.ledCount == 240)
        #expect(cfg.fps == 60)
        #expect(cfg.psuRatedAmps == 11.5)
        #expect(cfg.psuVoltage == 12)
        #expect(abs(cfg.scene.ambientIntensity - 1.00753) < 1e-5)
        #expect(abs(cfg.scene.dropIntensity - 1.1418717) < 1e-5)
        // 新字段：默认 RED 引擎参数
        let d = RedEngineSettings()
        #expect(cfg.red.mode == d.mode)
        #expect(cfg.red.standby == d.standby)
        #expect(cfg.red.masterBrightness == d.masterBrightness)
        #expect(cfg.red.speed == d.speed)
        #expect(cfg.red.tailLength == d.tailLength)
        #expect(cfg.red.pulseStrength == d.pulseStrength)
        #expect(cfg.red.transitionSmoothness == d.transitionSmoothness)
        #expect(cfg.red.standbySettleSeconds == d.standbySettleSeconds)
        #expect(cfg.red.waveCount == d.waveCount)
        #expect(cfg.red.chaseDirection == d.chaseDirection)
        #expect(cfg.red.strobeProtection == d.strobeProtection)
        #expect(cfg.red.palette == d.palette)
    }

    @Test("极简 JSON（只有一个字段）：其余字段全部按默认补齐")
    func minimalJSONFallsBack() throws {
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data(#"{"ledCount": 300}"#.utf8))
        #expect(cfg.ledCount == 300)
        #expect(cfg.fps == 30)
        #expect(cfg.wledPort == 4048)
        #expect(cfg.red == RedEngineSettings())
        #expect(cfg.scene == SceneSettings())
    }

    @Test("red 部分字段缺失：缺的补默认，已有的保留")
    func partialRedSection() throws {
        let json = """
        {"red": {"masterBrightness": 0.66, "mode": "manual", "manualScene": "inferno", "speed": 1.75, "waveCount": 5}}
        """
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        #expect(abs(cfg.red.masterBrightness - 0.66) < 1e-6)
        #expect(cfg.red.mode == .manual)
        #expect(cfg.red.manualScene == .inferno)
        #expect(abs(cfg.red.speed - 1.75) < 1e-6)
        #expect(cfg.red.waveCount == 5)
        // 未写的字段回默认
        #expect(cfg.red.standby == .bloodFlow)
        #expect(abs(cfg.red.sensitivity - 1.0) < 1e-6)
        #expect(cfg.red.palette == RedPaletteSettings())
    }

    @Test("red 字段类型损坏：整段回退默认，不影响其它配置")
    func corruptedRedSection() throws {
        let json = #"{"ledCount": 180, "red": "not-an-object"}"#
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        #expect(cfg.ledCount == 180)
        #expect(cfg.red == RedEngineSettings())
    }

    @Test("全部 RED 参数编码 → 解码 round trip 完全一致（持久化）")
    func redSettingsRoundTrip() throws {
        var cfg = AppConfig()
        var red = RedEngineSettings()
        red.masterBrightness = 0.72
        red.energy = 1.35
        red.speed = 1.6
        red.sensitivity = 1.4
        red.saturation = 0.8
        red.tailLength = 0.8
        red.pulseStrength = 1.25
        red.transitionSmoothness = 0.7
        red.standby = .redBreathing
        red.standbySettleSeconds = 5.5
        red.waveCount = 5
        red.chaseDirection = .reverse
        red.mode = .manual
        red.manualScene = .fireChaser
        red.strobeProtection = false
        red.palette.deepBloodRed = 50
        red.palette.hotRed = 25
        red.palette.warmWhite = 0
        red.palette.saturation = 1.2
        red.palette.direction = .mirrored
        cfg.red = red
        cfg.ledCount = 300

        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(AppConfig.self, from: data)
        #expect(back == cfg)
        #expect(back.red.palette.direction == .mirrored)
        #expect(back.red.manualScene == .fireChaser)
        #expect(back.red.strobeProtection == false)
    }

    @Test("写入磁盘文件再读取：配置持久化可靠")
    func persistedToDisk() throws {
        var cfg = AppConfig()
        cfg.red.speed = 1.9
        cfg.red.mode = .manual
        cfg.red.manualScene = .acidTrance
        cfg.red.palette.lavaOrange = 30

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("djle-config-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        try JSONEncoder().encode(cfg).write(to: url, options: .atomic)
        let loaded = try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: url))
        #expect(loaded == cfg)
        #expect(loaded.red.manualScene == .acidTrance)
        #expect(loaded.red.palette.lavaOrange == 30)
    }

    @Test("sanitized 钳制越界的 RED 参数")
    func sanitizedClampsRed() {
        var cfg = AppConfig()
        cfg.red.masterBrightness = 5
        cfg.red.energy = 9
        cfg.red.speed = 99
        cfg.red.sensitivity = 0
        cfg.red.saturation = 3
        cfg.red.tailLength = -1
        cfg.red.pulseStrength = 5
        cfg.red.transitionSmoothness = 4
        cfg.red.standbySettleSeconds = 0.1
        cfg.red.waveCount = 99
        cfg.red.palette.deepBloodRed = 999
        cfg.red.palette.hotRed = -5
        cfg.red.palette.saturation = 9
        let c = cfg.sanitized()
        #expect(c.red.masterBrightness == RedEngineSettings.maxMasterBrightness)
        #expect(c.red.energy == 1.8)
        #expect(c.red.speed == 2.5)
        #expect(c.red.sensitivity == 0.4)
        #expect(c.red.saturation == 1.5)
        #expect(c.red.tailLength == 0.05)
        #expect(c.red.pulseStrength == 1.6)
        #expect(c.red.transitionSmoothness == 1.0)
        #expect(c.red.standbySettleSeconds == 1.5)
        #expect(c.red.waveCount == 6)
        #expect(c.red.palette.deepBloodRed == 100)
        #expect(c.red.palette.hotRed == 0)
        #expect(c.red.palette.saturation == 1.5)
    }
}
