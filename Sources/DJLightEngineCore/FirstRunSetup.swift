import Foundation

// MARK: - 灯带硬件选项（首次配置向导 + 设备页）

/// 数据线灯带型号。这里记录的是"用户声明的灯带型号"，用于向导预设与故障排查；
/// 实际 LED 类型 / GPIO / 颜色顺序仍必须在 WLED 固件里设置为一致，否则颜色会错乱。
public enum LEDChipset: String, Codable, CaseIterable, Sendable {
    case ws2815
    case ws2812b
    case ws2811
    case sk6812
    case other

    public var displayName: String {
        switch self {
        case .ws2815: return "WS2815（12V 单线可寻址 RGB）"
        case .ws2812b: return "WS2812B（5V 单线可寻址 RGB）"
        case .ws2811: return "WS2811（12V 单线可寻址 RGB）"
        case .sk6812: return "SK6812（5V，可为 RGB 或 RGBW）"
        case .other: return "其他 / 暂不确定"
        }
    }

    public var shortName: String {
        switch self {
        case .ws2815: return "WS2815"
        case .ws2812b: return "WS2812B"
        case .ws2811: return "WS2811"
        case .sk6812: return "SK6812"
        case .other: return "自定义"
        }
    }

    /// 灯带额定电压（V）。12V 灯带绝不能接到 24V 电源，反之亦然。
    public var nominalVoltage: Float {
        switch self {
        case .ws2815, .ws2811: return 12
        case .ws2812b, .sk6812: return 5
        case .other: return 12
        }
    }

    public var defaultLEDsPerMeter: Int {
        switch self {
        case .ws2815, .ws2812b: return 60
        case .ws2811: return 60
        case .sk6812: return 60
        case .other: return 60
        }
    }

    public var defaultColorOrder: LEDColorOrder {
        switch self {
        case .ws2815, .ws2812b, .ws2811, .sk6812: return .grb
        case .other: return .grb
        }
    }

    public var defaultColorMode: LEDColorMode {
        self == .sk6812 ? .rgbw : .rgb
    }

    /// 单通道满亮电流估算（mA），供 PowerLimiter 估算全白电流。
    public var defaultMilliampsPerChannel: Float {
        switch self {
        case .ws2815: return 15
        case .ws2812b: return 20
        case .ws2811: return 18
        case .sk6812: return 15
        case .other: return 15
        }
    }

    public var note: String {
        switch self {
        case .ws2815:
            return "双信号备份线；12V 供电。每米 60 或 96 颗，3 米约 180 颗（以实际可寻址像素为准）。"
        case .ws2812b:
            return "5V 供电，电流大、压降明显，长灯带需多点供电；确认电源是 5V。"
        case .ws2811:
            return "12V 供电，常见于 30/60 颗每米的灯带或灯串。"
        case .sk6812:
            return "5V 供电；RGBW 版本有 4 个通道。本软件当前 DDP 实时输出为 3 通道 RGB，W 通道不会单独驱动。"
        case .other:
            return "请自行在 WLED 中设置一致的 LED 类型、颜色顺序与电源参数。"
        }
    }
}

public enum LEDColorMode: String, Codable, CaseIterable, Sendable {
    case rgb
    case rgbw

    public var displayName: String {
        switch self {
        case .rgb: return "RGB（3 通道）"
        case .rgbw: return "RGBW（4 通道）"
        }
    }
}

public enum LEDColorOrder: String, Codable, CaseIterable, Sendable {
    case grb
    case rgb
    case brg
    case bgr

    public var displayName: String { rawValue.uppercased() }

    public var note: String {
        switch self {
        case .grb: return "WS281x 最常见的出厂顺序；若红绿互换，改为 RGB 或 BRG"
        case .rgb: return "部分 WS2815 / 灯串为 RGB 顺序"
        case .brg: return "少数灯带为 BRG"
        case .bgr: return "少数灯带为 BGR"
        }
    }
}

// MARK: - 参考硬件预设

/// 默认硬件参考配置（仅作推荐，不强制）：ESP32 + WLED、Wi-Fi、DDP、UDP 4048、WS2815、12V、60 LED/m、3 m → 约 180 像素。
public struct SetupHardwarePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let controller: String
    public let connection: String
    public let protocolName: String
    public let udpPort: UInt16
    public let chipset: LEDChipset
    public let voltage: Float
    public let ledsPerMeter: Int
    public let lengthMeters: Double
    public let gpioNote: String
    public let summary: String

    public var pixelCount: Int { Int((Double(ledsPerMeter) * lengthMeters).rounded()) }

    public static let ws2815Default = SetupHardwarePreset(
        id: "ws2815-12v-60-3m",
        name: "WS2815 · 12V · 60 LED/m · 3 m",
        controller: "ESP32 + WLED",
        connection: "Wi-Fi",
        protocolName: "DDP",
        udpPort: 4048,
        chipset: .ws2815,
        voltage: 12,
        ledsPerMeter: 60,
        lengthMeters: 3,
        gpioNote: "GPIO 按你的控制器接线（GLEDOPTO GL-C-016WL-D 默认为 GPIO16）",
        summary: "3 米 60 颗/米 = 约 180 个可寻址像素。像素数始终以 WLED 配置 / 实际灯带为准。"
    )

    public static let all: [SetupHardwarePreset] = [
        ws2815Default,
        SetupHardwarePreset(
            id: "ws2815-12v-96-3m",
            name: "WS2815 · 12V · 96 LED/m · 3 m",
            controller: "ESP32 + WLED", connection: "Wi-Fi", protocolName: "DDP", udpPort: 4048,
            chipset: .ws2815, voltage: 12, ledsPerMeter: 96, lengthMeters: 3,
            gpioNote: "GPIO 按你的控制器接线（GLEDOPTO 默认为 GPIO16）",
            summary: "3 米 96 颗/米 = 约 288 个可寻址像素；请确认 WLED 的 LED 数量设置一致。"
        ),
        SetupHardwarePreset(
            id: "ws2812b-5v-60-3m",
            name: "WS2812B · 5V · 60 LED/m · 3 m",
            controller: "ESP32 + WLED", connection: "Wi-Fi", protocolName: "DDP", udpPort: 4048,
            chipset: .ws2812b, voltage: 5, ledsPerMeter: 60, lengthMeters: 3,
            gpioNote: "GPIO 按你的控制器接线",
            summary: "5V 灯带：请使用 5V 电源，不要接 12V。"
        ),
        SetupHardwarePreset(
            id: "sk6812-5v-60-3m",
            name: "SK6812 · 5V · 60 LED/m · 3 m",
            controller: "ESP32 + WLED", connection: "Wi-Fi", protocolName: "DDP", udpPort: 4048,
            chipset: .sk6812, voltage: 5, ledsPerMeter: 60, lengthMeters: 3,
            gpioNote: "GPIO 按你的控制器接线",
            summary: "5V 灯带；RGBW 灯带当前按 RGB 三通道驱动（W 通道不启用）。"
        )
    ]
}

// MARK: - 首次配置向导

/// 12 步首次配置向导的步骤定义。顺序与产品任务书一致。
public enum SetupWizardStep: Int, CaseIterable, Identifiable, Sendable {
    case environment = 0
    case audioPermission
    case discoverWLED
    case manualIP
    case testConnection
    case stripModel
    case pixelCount
    case colorSetup
    case maxBrightness
    case stripTest
    case audioTest
    case finish

    public var id: Int { rawValue }
    public var number: Int { rawValue + 1 }
    public var total: Int { SetupWizardStep.allCases.count }

    public var title: String {
        switch self {
        case .environment: return "检查 macOS 环境"
        case .audioPermission: return "授权 Rekordbox 音频采集"
        case .discoverWLED: return "搜索局域网 WLED 设备"
        case .manualIP: return "手动输入 WLED 地址"
        case .testConnection: return "测试 WLED 网络通信"
        case .stripModel: return "选择灯带型号"
        case .pixelCount: return "配置灯珠数量"
        case .colorSetup: return "RGB / RGBW 与颜色顺序"
        case .maxBrightness: return "设置最大亮度"
        case .stripTest: return "运行灯带测试"
        case .audioTest: return "测试音频输入"
        case .finish: return "完成初始化"
        }
    }

    public var subtitle: String {
        switch self {
        case .environment:
            return "确认系统版本与硬件架构；软件仅支持 macOS 14 及以上。"
        case .audioPermission:
            return "DJ Light Engine 通过 ScreenCaptureKit 只采集 Rekordbox 这一个应用正在播放的音频。需要在「屏幕与系统音频录制」里授权。"
        case .discoverWLED:
            return "通过 Bonjour（_wled._tcp）自动发现同一局域网内的 WLED 控制器；也可以跳过，下一步手动填写地址。"
        case .manualIP:
            return "填入控制器的 IP 或主机名（例如 192.168.1.50 或 wled.local）。端口默认 4048（DDP）。"
        case .testConnection:
            return "读取 /json/info 与 /json/config，确认设备是 WLED、固件版本与灯珠数量。"
        case .stripModel:
            return "选择与你的灯带一致的型号；向导会给出推荐的电压、每米灯珠数与电流估算。"
        case .pixelCount:
            return "像素数量以 WLED 配置 / 实际可寻址像素为准，不会写死为 180。可一键采用控制器上报的灯珠数。"
        case .colorSetup:
            return "选择 RGB 或 RGBW，并设置颜色顺序。颜色顺序必须与 WLED 固件中的设置一致，否则红绿会互换。"
        case .maxBrightness:
            return "统一亮度上限（最高 92%），所有风格与 Drop 都受它约束；电源余量不足时还会自动限流。"
        case .stripTest:
            return "向灯带发送 3 秒彩虹流动图案，确认 DDP → WLAN → WLED → 灯带链路已经打通。"
        case .audioTest:
            return "打开 Rekordbox 播放音乐，确认软件能收到音频并显示实时电平。"
        case .finish:
            return "配置已保存在本机（不会上传到任何服务器或 GitHub）。可以开始使用 Genre Studio。"
        }
    }

    public var systemImage: String {
        switch self {
        case .environment: return "laptopcomputer"
        case .audioPermission: return "waveform.badge.mic"
        case .discoverWLED: return "antenna.radiowaves.left.and.right"
        case .manualIP: return "keyboard"
        case .testConnection: return "checkmark.shield"
        case .stripModel: return "lightbulb.led.wide"
        case .pixelCount: return "number"
        case .colorSetup: return "circle.hexagongrid"
        case .maxBrightness: return "sun.max"
        case .stripTest: return "play.circle"
        case .audioTest: return "waveform.path.ecg"
        case .finish: return "checkmark.seal"
        }
    }

    /// 必须完成才能继续的步骤（其余步骤可以跳过或稍后在设备页修改）
    public var isHardRequirement: Bool {
        switch self {
        case .manualIP, .pixelCount, .maxBrightness: return true
        default: return false
        }
    }

    /// 是否允许"跳过此步"（纯硬件联调步骤没有硬件时也不至于卡死）
    public var isSkippable: Bool {
        switch self {
        case .audioPermission, .discoverWLED, .manualIP, .testConnection, .stripTest, .audioTest:
            return true
        default:
            return false
        }
    }
}

/// 向导的纯逻辑部分：输入校验、默认值应用、步骤推进（无 UI 依赖，可单元测试）。
public enum SetupWizardRules {
    /// 清理用户输入的 WLED 地址：去掉 http(s):// 前缀、路径与首尾空白。
    public static func normalizeHost(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if let r = s.range(of: "http://", options: [.caseInsensitive]) { s = String(s[r.upperBound...]) }
        if let r = s.range(of: "https://", options: [.caseInsensitive]) { s = String(s[r.upperBound...]) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 合法的 IP（IPv4）/ 主机名 / `.local` 名称：非空、无空格、只含字母数字点与连字符。
    public static func isValidHost(_ raw: String) -> Bool {
        let s = normalizeHost(raw)
        guard !s.isEmpty, s.count <= 253 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        guard !s.hasPrefix("."), !s.hasPrefix("-"), !s.hasSuffix("."), !s.hasSuffix("-") else { return false }
        guard !s.contains("..") else { return false }
        // 纯数字与点：按 IPv4 检查
        if s.allSatisfy({ $0.isNumber || $0 == "." }) {
            let parts = s.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 4 else { return false }
            for p in parts {
                guard let n = Int(p), n >= 0, n <= 255, String(n) == p || p == "0" else { return false }
            }
            return true
        }
        return true
    }

    public static func clampPixels(_ value: Int, max maxSupported: Int) -> Int {
        min(max(value, 1), max(maxSupported, 1))
    }

    /// 统一亮度上限：0.05 … 0.92（与引擎硬上限一致）。
    public static func clampBrightness(_ value: Float) -> Float {
        min(max(value, 0.05), 0.92)
    }

    /// 把某个灯带型号的推荐参数写入配置（不覆盖 WLED 地址与像素数以外的用户数据）。
    public static func applyChipset(_ chipset: LEDChipset, to config: inout AppConfig) {
        config.ledChipset = chipset
        config.psuVoltage = chipset.nominalVoltage
        config.ledsPerMeter = chipset.defaultLEDsPerMeter
        config.ledColorMode = chipset.defaultColorMode
        config.ledColorOrder = chipset.defaultColorOrder
        config.milliampsPerChannel = chipset.defaultMilliampsPerChannel
    }

    /// 应用一套完整参考预设（WS2815 12V 60/m 3m 等）。
    public static func applyPreset(_ preset: SetupHardwarePreset, to config: inout AppConfig) {
        applyChipset(preset.chipset, to: &config)
        config.ledsPerMeter = preset.ledsPerMeter
        config.ledCount = clampPixels(preset.pixelCount, max: preset.pixelCount)
        config.maxSupportedLEDs = max(config.maxSupportedLEDs, preset.pixelCount)
        config.psuVoltage = preset.voltage
        config.wledPort = preset.udpPort
    }

    /// 完成向导：写入 firstRunCompleted，并把配置整理到合法范围。
    @discardableResult
    public static func finalize(_ config: inout AppConfig) -> AppConfig {
        config.ledCount = clampPixels(config.ledCount, max: config.maxSupportedLEDs)
        config.red.masterBrightness = clampBrightness(config.red.masterBrightness)
        config.firstRunCompleted = true
        config = config.sanitized()
        return config
    }
}

/// 向导运行态（界面层持有，保存在 AppModel；纯逻辑便于测试）。
public struct SetupWizardState: Equatable, Sendable {
    public var step: SetupWizardStep = .environment
    public var hostDraft: String = ""
    public var probeSucceeded: Bool = false
    public var probeMessage: String = ""
    public var didRunStripTest: Bool = false
    public var skippedSteps: Set<Int> = []
    public var startedAt: Date = Date()

    public init() {}

    public var progress: Double {
        Double(step.rawValue + 1) / Double(SetupWizardStep.allCases.count)
    }

    public func canAdvance(config: AppConfig) -> Bool {
        if skippedSteps.contains(step.rawValue) && step.isSkippable { return true }
        switch step {
        case .manualIP:
            return SetupWizardRules.isValidHost(hostDraft)
        case .pixelCount:
            return config.ledCount >= 1 && config.ledCount <= max(config.maxSupportedLEDs, 1)
        case .maxBrightness:
            return config.red.masterBrightness >= 0.05 && config.red.masterBrightness <= 0.92
        case .testConnection:
            return probeSucceeded
        default:
            return true
        }
    }

    public mutating func skipCurrent() {
        guard step.isSkippable, step != .finish else { return }
        skippedSteps.insert(step.rawValue)
    }

    /// 成功进入下一步；返回是否真的前进。最后一步（finish）不再前移。
    @discardableResult
    public mutating func goNext(config: AppConfig) -> Bool {
        guard step != .finish, canAdvance(config: config) else { return false }
        if step == .manualIP {
            // 离开手动地址步骤时确认把地址写入配置（由调用方负责写 config.wledHost）
        }
        if let next = SetupWizardStep(rawValue: step.rawValue + 1) {
            step = next
            return true
        }
        return false
    }

    @discardableResult
    public mutating func goBack() -> Bool {
        guard let prev = SetupWizardStep(rawValue: step.rawValue - 1) else { return false }
        step = prev
        return true
    }

    public mutating func reset() {
        self = SetupWizardState()
    }
}
