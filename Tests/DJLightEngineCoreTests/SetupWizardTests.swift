import Testing
import Foundation
@testable import DJLightEngineCore

@Suite("首次配置向导与灯带选项")
struct SetupWizardTests {

    @Test("向导共 12 步，顺序与任务书一致，编号从 1 开始")
    func twelveStepsInOrder() {
        let steps = SetupWizardStep.allCases
        #expect(steps.count == 12)
        #expect(steps.map(\.number) == Array(1...12))
        let titles = steps.map(\.title)
        #expect(titles[0].contains("环境"))
        #expect(titles[1].contains("Rekordbox"))
        #expect(titles[2].contains("搜索"))
        #expect(titles[3].contains("手动"))
        #expect(titles[4].contains("测试"))
        #expect(titles[5].contains("灯带型号"))
        #expect(titles[6].contains("灯珠数量"))
        #expect(titles[7].contains("RGB"))
        #expect(titles[8].contains("亮度"))
        #expect(titles[9].contains("灯带测试"))
        #expect(titles[10].contains("音频"))
        #expect(titles[11].contains("完成"))
        #expect(steps.map(\.number) == steps.map { $0.rawValue + 1 })
    }

    @Test("WLED 地址规范化与校验：IP / 主机名 / .local 合法，越界与带协议路径的垃圾输入被拒绝")
    func hostValidation() {
        #expect(SetupWizardRules.normalizeHost("  http://192.168.1.50/json  ") == "192.168.1.50")
        #expect(SetupWizardRules.normalizeHost("https://wled.local/") == "wled.local")
        #expect(SetupWizardRules.isValidHost("192.168.1.50"))
        #expect(SetupWizardRules.isValidHost("http://192.168.1.50/"))
        #expect(SetupWizardRules.isValidHost("wled.local"))
        #expect(SetupWizardRules.isValidHost("wled-1"))
        #expect(!SetupWizardRules.isValidHost(""))
        #expect(!SetupWizardRules.isValidHost("   "))
        #expect(!SetupWizardRules.isValidHost("192.168.1.256"))
        #expect(!SetupWizardRules.isValidHost("192.168.1"))
        #expect(!SetupWizardRules.isValidHost("192.168.1.50.1"))
        #expect(!SetupWizardRules.isValidHost("abc def"))
        #expect(!SetupWizardRules.isValidHost("-bad.host"))
        #expect(!SetupWizardRules.isValidHost("bad..host"))
    }

    @Test("默认参考预设：ESP32 + WLED / Wi-Fi / DDP / 4048 / WS2815 / 12V / 60 LED/m / 3m → 180 像素")
    func defaultPreset() {
        let p = SetupHardwarePreset.ws2815Default
        #expect(p.controller == "ESP32 + WLED")
        #expect(p.connection == "Wi-Fi")
        #expect(p.protocolName == "DDP")
        #expect(p.udpPort == 4048)
        #expect(p.chipset == .ws2815)
        #expect(p.voltage == 12)
        #expect(p.ledsPerMeter == 60)
        #expect(p.lengthMeters == 3)
        #expect(p.pixelCount == 180)
        #expect(SetupHardwarePreset.all.contains(where: { $0.ledsPerMeter == 96 }))
        var cfg = AppConfig()
        cfg.ledCount = 42
        SetupWizardRules.applyPreset(p, to: &cfg)
        #expect(cfg.ledChipset == .ws2815)
        #expect(cfg.ledCount == 180)
        #expect(cfg.psuVoltage == 12)
        #expect(cfg.ledsPerMeter == 60)
        #expect(cfg.wledPort == 4048)
        #expect(cfg.ledColorMode == .rgb)
        #expect(cfg.ledColorOrder == .grb)
        #expect(cfg.milliampsPerChannel == 15)
    }

    @Test("选择灯带型号会写入对应电压 / 电流 / 颜色模式，像素数不被预设以外强制写死")
    func chipsetApply() {
        var cfg = AppConfig()
        SetupWizardRules.applyChipset(.ws2812b, to: &cfg)
        #expect(cfg.psuVoltage == 5)
        #expect(cfg.milliampsPerChannel == 20)
        #expect(cfg.ledColorMode == .rgb)
        SetupWizardRules.applyChipset(.sk6812, to: &cfg)
        #expect(cfg.psuVoltage == 5)
        #expect(cfg.ledColorMode == .rgbw)
        #expect(cfg.ledColorOrder == .grb)
        SetupWizardRules.applyChipset(.ws2815, to: &cfg)
        #expect(cfg.psuVoltage == 12)
        #expect(cfg.milliampsPerChannel == 15)
        #expect(cfg.ledColorMode == .rgb)
        // 96 LED/m × 3m 预设 = 288 像素
        let p96 = SetupHardwarePreset.all.first { $0.ledsPerMeter == 96 }!
        SetupWizardRules.applyPreset(p96, to: &cfg)
        #expect(cfg.ledCount == 288)
        #expect(cfg.maxSupportedLEDs >= 288)
    }

    @Test("像素数与亮度钳制在安全范围内（亮度 ≤ 0.92）")
    func clamps() {
        #expect(SetupWizardRules.clampPixels(0, max: 300) == 1)
        #expect(SetupWizardRules.clampPixels(500, max: 300) == 300)
        #expect(SetupWizardRules.clampPixels(180, max: 0) == 1)
        #expect(SetupWizardRules.clampBrightness(0) == 0.05)
        #expect(SetupWizardRules.clampBrightness(1.5) == 0.92)
        #expect(SetupWizardRules.clampBrightness(0.6) == 0.6)
    }

    @Test("步骤推进：手动地址必须合法，连接测试未成功需显式跳过，完成后停在最后一步")
    func navigation() {
        var st = SetupWizardState()
        var cfg = AppConfig()
        #expect(st.step == .environment)
        #expect(st.progress > 0 && st.progress <= 1)
        var ok = st.goNext(config: cfg); #expect(ok); #expect(st.step == .audioPermission)
        ok = st.goNext(config: cfg); #expect(ok); #expect(st.step == .discoverWLED)
        ok = st.goNext(config: cfg); #expect(ok); #expect(st.step == .manualIP)
        // 非法地址不能前进
        st.hostDraft = "999.1.1.1"
        #expect(!st.canAdvance(config: cfg))
        ok = st.goNext(config: cfg); #expect(!ok); #expect(st.step == .manualIP)
        // 合法地址前进一步，到连接测试
        st.hostDraft = "http://192.168.1.50/"
        #expect(st.canAdvance(config: cfg))
        ok = st.goNext(config: cfg); #expect(ok); #expect(st.step == .testConnection)
        // 未测试通过：不能直接前进，但可以跳过
        #expect(!st.canAdvance(config: cfg))
        ok = st.goNext(config: cfg); #expect(!ok)
        st.skipCurrent()
        #expect(st.canAdvance(config: cfg))
        ok = st.goNext(config: cfg); #expect(ok); #expect(st.step == .stripModel)
        // 一路点到最后
        for _ in 0..<6 {
            let moved = st.goNext(config: cfg)
            #expect(moved)
        }
        #expect(st.step == .finish)
        ok = st.goNext(config: cfg); #expect(!ok)
        // 最后一步不能继续前进；返回上一步可用
        let back = st.goBack()
        #expect(back); #expect(st.step == .audioTest)
        // reset
        st.reset()
        #expect(st.step == .environment)
        #expect(st.skippedSteps.isEmpty)
        // 测试通过后可直接前进
        var st2 = SetupWizardState()
        st2.step = .testConnection
        st2.hostDraft = "wled.local"
        st2.probeSucceeded = true
        #expect(st2.canAdvance(config: cfg))
        ok = st2.goNext(config: cfg); #expect(ok); #expect(st2.step == .stripModel)
        // 像素数越界不能前进
        var st3 = SetupWizardState()
        st3.step = .pixelCount
        cfg.ledCount = 999; cfg.maxSupportedLEDs = 300
        #expect(!st3.canAdvance(config: cfg))
        cfg.ledCount = 180
        #expect(st3.canAdvance(config: cfg))
        // 亮度越界不能前进
        var st4 = SetupWizardState()
        st4.step = .maxBrightness
        cfg.red.masterBrightness = 0.99
        #expect(!st4.canAdvance(config: cfg))
        cfg.red.masterBrightness = 0.8
        #expect(st4.canAdvance(config: cfg))
        // 非可跳过步骤不能 skip
        st4.skipCurrent()
        #expect(st4.skippedSteps.isEmpty)
    }

    @Test("完成向导：写入 firstRunCompleted、钳制亮度并保留其它已有配置")
    func finalize() {
        var cfg = AppConfig()
        cfg.firstRunCompleted = false
        cfg.wledHost = "192.168.1.50"
        cfg.ledCount = 288
        cfg.maxSupportedLEDs = 300
        cfg.red.masterBrightness = 0.97
        cfg.genre.activeGenre = .rnb
        let done = SetupWizardRules.finalize(&cfg)
        #expect(done.firstRunCompleted)
        #expect(done.red.masterBrightness == 0.92)
        #expect(done.wledHost == "192.168.1.50")
        #expect(done.ledCount == 288)
        #expect(done.genre.activeGenre == .rnb)
        // 亮度低于下限时抬高到 0.05
        cfg.firstRunCompleted = false
        cfg.red.masterBrightness = 0.001
        let done2 = SetupWizardRules.finalize(&cfg)
        #expect(done2.red.masterBrightness == 0.05)
        #expect(done2.firstRunCompleted)
    }

    @Test("配置兼容：新字段可编码往返；旧配置缺字段补默认；损坏枚举回退默认且不使整份配置失效")
    func configRoundTripAndLegacy() throws {
        var cfg = AppConfig()
        cfg.firstRunCompleted = true
        cfg.ledChipset = .sk6812
        cfg.ledColorMode = .rgbw
        cfg.ledColorOrder = .brg
        cfg.ledCount = 240
        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(AppConfig.self, from: data)
        #expect(back.firstRunCompleted)
        #expect(back.ledChipset == .sk6812)
        #expect(back.ledColorMode == .rgbw)
        #expect(back.ledColorOrder == .brg)
        #expect(back.ledCount == 240)

        // 模拟 2.0 旧配置（没有 firstRunCompleted / ledChipset 等字段）
        let legacy = """
        {"wledHost":"192.168.1.50","wledPort":4048,"ledCount":180,"ledsPerMeter":60,"maxSupportedLEDs":300,"fps":30}
        """.data(using: .utf8)!
        let old = try JSONDecoder().decode(AppConfig.self, from: legacy)
        #expect(old.firstRunCompleted == false)
        #expect(old.ledChipset == .ws2815)
        #expect(old.ledColorMode == .rgb)
        #expect(old.ledColorOrder == .grb)
        #expect(old.wledHost == "192.168.1.50")
        #expect(old.ledCount == 180)

        // 损坏的枚举值：回退默认而不是整份配置解码失败
        let broken = """
        {"wledHost":"192.168.1.50","ledChipset":"NOT_A_CHIP","ledColorMode":42,"ledColorOrder":"zzz","firstRunCompleted":"yes"}
        """.data(using: .utf8)!
        let recovered = try JSONDecoder().decode(AppConfig.self, from: broken)
        #expect(recovered.ledChipset == .ws2815)
        #expect(recovered.ledColorMode == .rgb)
        #expect(recovered.ledColorOrder == .grb)
        #expect(recovered.firstRunCompleted == false)
        #expect(recovered.wledHost == "192.168.1.50")
    }

    @Test("sanitized 限制像素 / 电源 / 亮度在合理范围")
    func sanitizedBounds() {
        var c = AppConfig()
        c.maxSupportedLEDs = 99999
        c.ledCount = 5000
        c.ledsPerMeter = 0
        c.psuVoltage = 99
        c.red.masterBrightness = 1.0
        let s = c.sanitized()
        #expect(s.maxSupportedLEDs == 2048)
        #expect(s.ledCount == 2048)
        #expect(s.ledsPerMeter == 1)
        #expect(s.psuVoltage == 48)
        #expect(s.red.masterBrightness <= 0.92)
        #expect(c.red.masterBrightness == 1.0) // 原值不被就地修改
    }
}
