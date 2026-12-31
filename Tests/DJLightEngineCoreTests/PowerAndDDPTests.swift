import Testing
@testable import DJLightEngineCore

@Suite("功率保护与 DDP 协议")
struct PowerAndDDPTests {

    @Test("300 像素全白：13.5A 被限流到 9.2A 预算（80% × 11.5A）")
    func powerLimiterCapsFullWhite300() {
        var cfg = AppConfig()
        cfg.ledCount = 300
        cfg.psuRatedAmps = 11.5
        cfg.psuVoltage = 12
        cfg.psuReservePercent = 80
        cfg.milliampsPerChannel = 15

        var frame = [RGB](repeating: RGB(r: 1, g: 1, b: 1), count: 300)
        let before = PowerLimiter.estimateAmps(frame: frame, milliampsPerChannel: 15)
        #expect(abs(before - 13.5) < 0.001, "300 像素全白理论电流 = 13.5A")

        let report = PowerLimiter.apply(to: &frame, config: cfg)
        #expect(report.limited)
        #expect(report.estimatedAmps <= cfg.powerBudgetAmps + 0.001)
        #expect(abs(report.estimatedAmps - 9.2) < 0.001)
        #expect(abs(report.estimatedWatts - 110.4) < 0.05)
        #expect(abs(report.scale - 9.2 / 13.5) < 0.001)
        let after = PowerLimiter.estimateAmps(frame: frame, milliampsPerChannel: 15)
        #expect(after <= 9.2 + 0.001)
        #expect(abs(frame[0].r - 0.6815) < 0.005)
    }

    @Test("低亮度帧不会被限流改动")
    func lowFramesUntouched() {
        var cfg = AppConfig()
        cfg.ledCount = 180
        var frame = [RGB](repeating: RGB(r: 0.05, g: 0.02, b: 0.1), count: 180)
        let copy = frame
        let report = PowerLimiter.apply(to: &frame, config: cfg)
        #expect(!report.limited)
        #expect(report.scale == 1)
        #expect(frame == copy)
    }

    @Test("300 像素 DDP 单包：10 字节头 + 900 字节负载")
    func ddpPacketFor300Pixels() {
        var frame: [RGB] = []
        for i in 0..<300 { frame.append(RGB(r: Float(i) / 255.0, g: 0.5, b: 1.0)) }
        let (packets, next) = DDPProtocol.encode(frame: frame, sequence: 1)
        #expect(packets.count == 1, "300 像素 = 900 字节，应单包发送")
        let p = packets[0]
        #expect(p.count == 10 + 900)
        #expect(p[0] == 0x40)
        #expect(p[1] == 1)
        #expect(p[2] == 0x01)
        #expect(p[3] == 0x01)
        #expect(Array(p[4..<8]) == [0, 0, 0, 0])
        #expect(p[8] == 0x03)
        #expect(p[9] == 0x84, "length = 900 = 0x0384")
        #expect(p[10] == 0)
        #expect(p[11] == 128, "g=0.5 → 128")
        #expect(p[12] == 255)
        #expect(p[10 + 299 * 3] == 255)
        #expect(next == 2)
    }

    @Test("超过 480 像素自动分包：600 像素 → 2 包，offset 与序列号正确")
    func ddpChunking() {
        let frame = [RGB](repeating: RGB(r: 1, g: 0, b: 0), count: 600)
        let (packets, next) = DDPProtocol.encode(frame: frame, sequence: 15)
        #expect(packets.count == 2)
        #expect(packets[0].count == 10 + 1440)
        #expect(packets[1].count == 10 + 120 * 3)
        #expect(packets[0][1] == 15)
        #expect(packets[1][1] == 1, "序列号 15 后回到 1")
        #expect(next == 2)
        #expect(Array(packets[1][4..<8]) == [0, 0, 0x05, 0xA0], "第二包 offset = 1440")
        #expect(packets[1][8] == 0x01)
        #expect(packets[1][9] == 0x68, "120*3 = 360 = 0x0168")
    }

    @Test("空帧不产生报文")
    func emptyFrame() {
        let (packets, next) = DDPProtocol.encode(frame: [], sequence: 3)
        #expect(packets.isEmpty)
        #expect(next == 3)
    }

    @Test("满白理论电流")
    func fullWhiteAmps() {
        #expect(abs(PowerLimiter.fullWhiteAmps(ledCount: 300, milliampsPerChannel: 15) - 13.5) < 0.001)
        #expect(abs(PowerLimiter.fullWhiteAmps(ledCount: 180, milliampsPerChannel: 15) - 8.1) < 0.001)
    }

    @Test("配置越界自动修正")
    func configSanitized() {
        var c = AppConfig()
        c.ledCount = 9999
        c.fps = 240
        c.psuReservePercent = 5
        let s = c.sanitized()
        #expect(s.ledCount == 300)
        #expect(s.fps == 60)
        #expect(s.psuReservePercent == 10)
        #expect(abs(s.stripMeters - 5.0) < 0.001)
    }
}