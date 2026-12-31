import Foundation

// MARK: - DJ Light Engine 2.0 · Genre Lighting Profiles
//
// 一个音频分析引擎 + 一个灯光渲染引擎（GenreFieldRenderer）+ 七个内置风格 Profile + 一个自定义 Profile。
// 每个 Profile 只是数据（调色板 + 运动参数 + 状态参数），所有风格共用同一套像素渲染代码。

/// 音乐风格（7 个内置 + 1 个自定义槽位）
public enum GenreID: String, CaseIterable, Codable, Sendable {
    case techHouse
    case reggaeton
    case hipHop
    case afrobeats
    case amapiano
    case rnb
    case edmPop
    case custom

    /// 七个内置预设（不含 Custom）
    public static let builtIns: [GenreID] = [.techHouse, .reggaeton, .hipHop, .afrobeats, .amapiano, .rnb, .edmPop]

    public var isBuiltIn: Bool { self != .custom }

    /// 作为自定义 Profile 的动态模板时只能用内置风格
    public var templateID: GenreID { self == .custom ? .techHouse : self }

    public var displayName: String {
        switch self {
        case .techHouse: return "TECH HOUSE"
        case .reggaeton: return "REGGAETON"
        case .hipHop: return "HIP-HOP"
        case .afrobeats: return "AFROBEATS"
        case .amapiano: return "AMAPIANO"
        case .rnb: return "R&B"
        case .edmPop: return "EDM / POP"
        case .custom: return "CUSTOM"
        }
    }

    public var code: String {
        switch self {
        case .techHouse: return "PROFILE 01"
        case .reggaeton: return "PROFILE 02"
        case .hipHop: return "PROFILE 03"
        case .afrobeats: return "PROFILE 04"
        case .amapiano: return "PROFILE 05"
        case .rnb: return "PROFILE 06"
        case .edmPop: return "PROFILE 07"
        case .custom: return "PROFILE 08"
        }
    }

    /// 设计关键词（UI 卡片副标题）
    public var keywords: String {
        switch self {
        case .techHouse: return "UNDERGROUND / DARK / CRIMSON / INTENSE"
        case .reggaeton: return "LATIN / HOT / SENSUAL / RHYTHMIC / VIBRANT"
        case .hipHop: return "URBAN / BOLD / RAW / PUNCH / STREET"
        case .afrobeats: return "AFRO / SUNSET / WARM / RHYTHMIC / JOYFUL"
        case .amapiano: return "DEEP GROOVE / ROLLING BASS / SMOOTH / HYPNOTIC"
        case .rnb: return "INTIMATE / SMOOTH / DEEP / ROMANTIC / ATMOSPHERIC"
        case .edmPop: return "ENERGY / BUILD / IMPACT / DYNAMIC / MODERN"
        case .custom: return "YOUR PALETTE / YOUR MOTION"
        }
    }

    /// 简短氛围说明
    public var summary: String {
        switch self {
        case .techHouse: return "暗黑猩红 · Kick 脉冲 + 规律流动 · Drop 短暂猩红爆发"
        case .reggaeton: return "莓红珊瑚与金色 · 弹性错位脉冲 · 左右交替短距追逐"
        case .hipHop: return "铜金暖白 · 重低音冲击 · 暗场留白 · 克制简洁"
        case .afrobeats: return "日落橙金 · 平滑滚动光波 · 能量越高越暖越亮"
        case .amapiano: return "深紫底 + 暖金点缀 · 慢速滚动 · 长尾迹"
        case .rnb: return "午夜紫与玫瑰 · 缓慢呼吸 · 温柔沉浸不闪"
        case .edmPop: return "深蓝紫到紫罗兰 · Build 抬升 · Drop 紫 + 暖白强调"
        case .custom: return "自选主色 / 辅助色 / 强调色 · 自定比例、速度与响应"
        }
    }

    /// UI 强调色
    public var accentHex: UInt32 {
        switch self {
        case .techHouse: return 0xFF3146
        case .reggaeton: return 0xF06B5A
        case .hipHop: return 0xD58A45
        case .afrobeats: return 0xF49A43
        case .amapiano: return 0xC38A57
        case .rnb: return 0xA75D83
        case .edmPop: return 0x8C6BFF
        case .custom: return 0xF4DADA
        }
    }
}

// MARK: - 颜色

/// Profile 中的一个颜色（带权重）
public struct GenreColor: Codable, Equatable, Sendable {
    public var name: String
    public var hex: UInt32
    public var weight: Float

    public init(name: String, hex: UInt32, weight: Float) {
        self.name = name
        self.hex = hex
        self.weight = weight
    }

    public var rgb: RGB { RGB(hex: hex & 0xFFFFFF) }
    public var hexString: String {
        let h = hex & 0xFFFFFF
        return String(format: "#%06X", h)
    }
}

/// 一个调色板锚点（归一化权重 + 环形中心位置）
public struct GenrePaletteStop: Equatable, Sendable {
    public var color: RGB
    public var weight: Float
    public var center: Float
}

/// 通用加权环形调色板：任意颜色列表 → 0..1 颜色环上的平滑插值。
public enum GenrePalette {
    public static func stops(_ colors: [GenreColor], saturation: Float = 1.0) -> [GenrePaletteStop] {
        var items: [(RGB, Float)] = []
        var total: Float = 0
        for c in colors {
            let w = max(c.weight, 0)
            if w > 0.0001 {
                items.append((c.rgb, w))
                total += w
            }
        }
        if items.isEmpty {
            let valid = colors.isEmpty ? [GenreColor(name: "Black", hex: 0x000000, weight: 1)] : colors
            items = valid.map { ($0.rgb, 1) }
            total = Float(items.count)
        }
        var out: [GenrePaletteStop] = []
        out.reserveCapacity(items.count)
        var acc: Float = 0
        for (c, w) in items {
            let nw = w / total
            out.append(GenrePaletteStop(color: c.withSaturation(saturation), weight: nw, center: acc + nw / 2))
            acc += nw
        }
        return out
    }

    /// 环形平滑插值取色（与 RedPalette.color 相同的 smoothstep 逻辑）
    public static func color(at position: Float, stops: [GenrePaletteStop], saturation: Float = 1.0) -> RGB {
        guard !stops.isEmpty else { return .black }
        let p = position - floor(position)
        let n = stops.count
        if n == 1 { return stops[0].color.withSaturation(saturation) }
        var lower = stops[n - 1]
        var lowerC = lower.center - 1
        var upper = stops[0]
        var upperC = upper.center
        if p >= stops[n - 1].center {
            lower = stops[n - 1]
            lowerC = lower.center
            upper = stops[0]
            upperC = stops[0].center + 1
        } else {
            for i in 0..<(n - 1) where p < stops[i + 1].center {
                lower = stops[i]
                upper = stops[i + 1]
                lowerC = lower.center
                upperC = upper.center
                break
            }
        }
        let span = max(upperC - lowerC, 1e-5)
        var t = (p - lowerC) / span
        t = min(max(t, 0), 1)
        t = t * t * (3 - 2 * t)
        return RGB.lerp(lower.color, upper.color, t).withSaturation(saturation)
    }

    public static func color(at position: Float, colors: [GenreColor], saturation: Float = 1.0) -> RGB {
        color(at: position, stops: stops(colors, saturation: saturation), saturation: saturation)
    }

    /// 归一化到满值 V=1：颜色提供色相/饱和度，亮度由渲染器单独控制。
    @inline(__always)
    public static func chroma(_ c: RGB) -> RGB {
        let m = max(c.r, max(c.g, c.b))
        if m <= 1e-4 { return .black }
        let k = 1 / m
        return RGB(r: c.r * k, g: c.g * k, b: c.b * k)
    }
}

// MARK: - 渲染参数类型

/// 统一灯光状态：四种状态，所有风格共用同一套状态机。
public enum GenreState: String, CaseIterable, Codable, Sendable {
    case idle
    case groove
    case buildBreak
    case dropImpact

    public var code: String {
        switch self {
        case .idle: return "STATE 01"
        case .groove: return "STATE 02"
        case .buildBreak: return "STATE 03"
        case .dropImpact: return "STATE 04"
        }
    }

    public var displayName: String {
        switch self {
        case .idle: return "IDLE"
        case .groove: return "GROOVE"
        case .buildBreak: return "BUILD / BREAK"
        case .dropImpact: return "DROP / IMPACT"
        }
    }
}

/// 脉冲的空间形态（一条灯带上的不同“空间效果”，不是多台灯具）
public enum PulsePattern: String, CaseIterable, Codable, Sendable {
    case centerOut    // 中心向两端扩散
    case inward       // 两端向中心聚拢
    case whole        // 全灯带脉冲
    case stagger      // 左右半区错位脉冲
    case none

    public var displayName: String {
        switch self {
        case .centerOut: return "中心扩散"
        case .inward: return "两端聚拢"
        case .whole: return "全灯带"
        case .stagger: return "左右错位"
        case .none: return "无脉冲"
        }
    }
}

/// 流动方向
public enum FlowDirection: String, CaseIterable, Codable, Sendable {
    case forward
    case reverse
    case alternate   // 按小节左右交替
    case mirrored    // 镜像对称

    public var displayName: String {
        switch self {
        case .forward: return "正向 →"
        case .reverse: return "反向 ←"
        case .alternate: return "左右交替 ⇄"
        case .mirrored: return "镜像对称"
        }
    }
}

/// DROP / IMPACT 的爆发方式（不同 Profile 不同表达，共用同一套包络代码）
public enum ImpactStyle: String, CaseIterable, Codable, Sendable {
    case crimsonBurst   // Tech House 模板：整条快速提亮 + 猩红 + 白热强调 + 反向追逐
    case coralGoldLift  // Reggaeton：珊瑚 + 金色共同抬升，弹性脉冲
    case amberPunch     // Hip-Hop：短促有力冲击后快速回落暗场
    case goldenRoll     // Afrobeats：整条暖金色抬升 + 滚动光波
    case goldLift       // Amapiano：深紫平滑向金色过渡（慢起慢落）
    case roseBloom      // R&B：玫瑰色缓慢绽放，无频闪、无追逐
    case violetBurst    // EDM / Pop：紫罗兰 + 暖白短暂强调 + 双向追逐
}

/// 逻辑分区（仅软件内部的连续灯带分区，Zone A/B/C 不是三条独立灯带）
public enum GenreZone: Int, CaseIterable, Sendable {
    case a = 0
    case b = 1
    case c = 2

    public static func of(pixel: Int, ledCount: Int) -> GenreZone {
        let n = max(ledCount, 1)
        let third = Double(n) / 3.0
        let x = Double(pixel)
        if x < third { return .a }
        if x < third * 2 { return .b }
        return .c
    }
}

// MARK: - 运动参数（同一套渲染器的 Profile 配置）

public struct GenreMotion: Equatable, Sendable {
    // 色彩
    public var paletteSaturation: Float = 1.0
    public var colorDriftSpeed: Float = 0.02     // 颜色环漂移速度（环/秒）
    public var colorSpread: Float = 0.6          // 位置 → 颜色环的映射幅度
    public var energyColorShift: Float = 0.1     // 能量越高，颜色向高权重/强调色方向偏移
    // 流动
    public var flowSpeed: Float = 0.06           // 波头移动速度（条长/秒）
    public var waveCount: Int = 3
    public var flowDirection: FlowDirection = .forward
    public var tailLength: Float = 0.5           // 0..1
    public var flowStiffness: Float = 0.5        // 0 = 液态柔和，1 = 波头利落
    // IDLE
    public var idleLevel: Float = 0.10
    public var idleFlow: Float = 0.8
    public var idleBreath: Float = 0.35
    public var idleBreathRate: Float = 0.14
    public var idleSpeedScale: Float = 0.55
    // GROOVE
    public var grooveBase: Float = 0.06
    public var grooveFlow: Float = 0.5
    public var grooveBassWave: Float = 0.3
    public var groovePulse: Float = 0.6
    public var pulsePattern: PulsePattern = .centerOut
    public var pulseDecay: Float = 7.0           // 包络衰减速度（/秒）
    public var pulseWidth: Float = 0.18          // 扩散环宽度
    public var pulseElastic: Float = 0.0         // 弹性回弹（Reggaeton / Afrobeats）
    public var grooveChase: Float = 0.3
    public var chaseCount: Int = 2
    public var chaseSpeed: Float = 0.35
    public var chaseSpan: Float = 1.0            // 1 = 全灯带；<1 = 短距离追逐
    public var chaseDirection: ChaseDirection = .both
    public var grooveBreath: Float = 0.22
    public var grooveSparkle: Float = 0.18       // 高频粒子
    public var transientAccent: Float = 0.0      // 中频瞬态 → 强调色点缀
    public var darkGap: Float = 0.0              // 暗场留白：没有 hit 时压暗
    public var lowResponse: Float = 1.0
    public var vocalLift: Float = 0.0            // 中频（人声代理）提升亮度
    // BUILD / BREAK
    public var buildGain: Float = 0.35
    public var buildSpeedUp: Float = 0.8
    public var breakLevel: Float = 0.45
    public var breakSpeed: Float = 0.55
    // DROP / IMPACT
    public var impact: ImpactStyle = .crimsonBurst
    public var impactStrength: Float = 1.0
    public var impactDuration: Float = 2.2
    public var impactAccentIndex: Int = 4        // 强调色在 colors 中的下标
    public var impactFlash: Bool = true          // 是否允许短暂亮色强调（R&B / Amapiano 关闭）
    public var impactCooldown: Float = 5.5
}

/// 完整 Profile：id + 调色板 + 运动参数
public struct GenreProfile: Equatable, Sendable {
    public var id: GenreID
    public var colors: [GenreColor]
    public var motion: GenreMotion
    /// 切换到此 Profile 的过渡时长（秒）；0 = 使用全局 transitionSmoothness 换算
    public var transitionSeconds: Float = 0
    /// 自定义 Profile 的专属亮度倍率（内置为 1）
    public var brightnessTrim: Float = 1
    /// 节拍/低频响应倍率（自定义 Profile 的 beatSensitivity；内置为 1）
    public var sensitivityScale: Float = 1
    /// 对应的自定义 Profile id（仅 id == .custom 时非空）
    public var customProfileID: UUID? = nil
    public var displayName: String = ""
    public var summary: String = ""
    public var keywords: String = ""

    public init(id: GenreID, colors: [GenreColor], motion: GenreMotion) {
        self.id = id
        self.colors = colors
        self.motion = motion
        self.displayName = id.displayName
        self.summary = id.summary
        self.keywords = id.keywords
    }
}

// MARK: - 自定义 Profile（用户保存，持久化在 config.json 的 genre.customProfiles）

public struct CustomGenreProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    // 三种颜色（主色 / 辅助色 / 强调色）
    public var primaryHex: UInt32
    public var secondaryHex: UInt32
    public var accentHex: UInt32
    // 颜色比例（0–100，会归一化）
    public var primaryRatio: Float
    public var secondaryRatio: Float
    public var accentRatio: Float
    // 用户可调参数
    public var brightness: Float        // 0.25–1.0
    public var flowSpeed: Float         // 0.2–2.5（倍率）
    public var beatSensitivity: Float   // 0.3–2.0（倍率）
    public var lowResponse: Float       // 0–2.0
    public var tailLength: Float        // 0–1
    public var transitionSeconds: Float // 0.1–3.0
    /// 动态模板：借用哪个内置风格的动态特征（默认 Tech House 模板）
    public var template: GenreID

    public static let maxProfiles = 24
    public static let maxNameLength = 28

    public init(
        id: UUID = UUID(),
        name: String = "My Custom",
        primaryHex: UInt32 = 0xB30C25,
        secondaryHex: UInt32 = 0x470009,
        accentHex: UInt32 = 0xF4DADA,
        primaryRatio: Float = 55,
        secondaryRatio: Float = 30,
        accentRatio: Float = 15,
        brightness: Float = 0.9,
        flowSpeed: Float = 1.0,
        beatSensitivity: Float = 1.0,
        lowResponse: Float = 1.0,
        tailLength: Float = 0.55,
        transitionSeconds: Float = 0.8,
        template: GenreID = .techHouse
    ) {
        self.id = id
        self.name = name
        self.primaryHex = primaryHex
        self.secondaryHex = secondaryHex
        self.accentHex = accentHex
        self.primaryRatio = primaryRatio
        self.secondaryRatio = secondaryRatio
        self.accentRatio = accentRatio
        self.brightness = brightness
        self.flowSpeed = flowSpeed
        self.beatSensitivity = beatSensitivity
        self.lowResponse = lowResponse
        self.tailLength = tailLength
        self.transitionSeconds = transitionSeconds
        self.template = template
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, primaryHex, secondaryHex, accentHex
        case primaryRatio, secondaryRatio, accentRatio
        case brightness, flowSpeed, beatSensitivity, lowResponse, tailLength, transitionSeconds, template
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CustomGenreProfile()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        primaryHex = try c.decodeIfPresent(UInt32.self, forKey: .primaryHex) ?? d.primaryHex
        secondaryHex = try c.decodeIfPresent(UInt32.self, forKey: .secondaryHex) ?? d.secondaryHex
        accentHex = try c.decodeIfPresent(UInt32.self, forKey: .accentHex) ?? d.accentHex
        primaryRatio = try c.decodeIfPresent(Float.self, forKey: .primaryRatio) ?? d.primaryRatio
        secondaryRatio = try c.decodeIfPresent(Float.self, forKey: .secondaryRatio) ?? d.secondaryRatio
        accentRatio = try c.decodeIfPresent(Float.self, forKey: .accentRatio) ?? d.accentRatio
        brightness = try c.decodeIfPresent(Float.self, forKey: .brightness) ?? d.brightness
        flowSpeed = try c.decodeIfPresent(Float.self, forKey: .flowSpeed) ?? d.flowSpeed
        beatSensitivity = try c.decodeIfPresent(Float.self, forKey: .beatSensitivity) ?? d.beatSensitivity
        lowResponse = try c.decodeIfPresent(Float.self, forKey: .lowResponse) ?? d.lowResponse
        tailLength = try c.decodeIfPresent(Float.self, forKey: .tailLength) ?? d.tailLength
        transitionSeconds = try c.decodeIfPresent(Float.self, forKey: .transitionSeconds) ?? d.transitionSeconds
        template = try c.decodeIfPresent(GenreID.self, forKey: .template) ?? d.template
    }

    public func sanitized() -> CustomGenreProfile {
        var p = self
        let trimmed = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        p.name = trimmed.isEmpty ? "My Custom" : String(trimmed.prefix(CustomGenreProfile.maxNameLength))
        p.primaryHex = p.primaryHex & 0xFFFFFF
        p.secondaryHex = p.secondaryHex & 0xFFFFFF
        p.accentHex = p.accentHex & 0xFFFFFF
        p.primaryRatio = min(max(p.primaryRatio, 0), 100)
        p.secondaryRatio = min(max(p.secondaryRatio, 0), 100)
        p.accentRatio = min(max(p.accentRatio, 0), 100)
        if p.primaryRatio + p.secondaryRatio + p.accentRatio < 1 {
            p.primaryRatio = 55; p.secondaryRatio = 30; p.accentRatio = 15
        }
        p.brightness = min(max(p.brightness, 0.25), 1.0)
        p.flowSpeed = min(max(p.flowSpeed, 0.2), 2.5)
        p.beatSensitivity = min(max(p.beatSensitivity, 0.3), 2.0)
        p.lowResponse = min(max(p.lowResponse, 0.0), 2.0)
        p.tailLength = min(max(p.tailLength, 0.0), 1.0)
        p.transitionSeconds = min(max(p.transitionSeconds, 0.1), 3.0)
        p.template = p.template.isBuiltIn ? p.template : .techHouse
        return p
    }

    public var colors: [GenreColor] {
        let s = sanitized()
        return [
            GenreColor(name: "主色", hex: s.primaryHex, weight: s.primaryRatio),
            GenreColor(name: "辅助色", hex: s.secondaryHex, weight: s.secondaryRatio),
            GenreColor(name: "强调色", hex: s.accentHex, weight: s.accentRatio),
        ]
    }
}

// MARK: - Genre 引擎设置（持久化到 AppConfig.genre）

public struct GenreEngineSettings: Codable, Equatable, Sendable {
    /// 当前选中的风格
    public var activeGenre: GenreID = .techHouse
    /// Auto Lighting：开 = 当前 Profile 自动处理 Groove / Build / Break / Drop；关 = 锁定 GROOVE（Tech House 时为手动场景）
    public var autoLighting: Bool = true
    /// 自定义 Profile 列表（持久化）
    public var customProfiles: [CustomGenreProfile] = []
    /// 当前选中的自定义 Profile
    public var selectedCustomID: UUID? = nil

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case activeGenre, autoLighting, customProfiles, selectedCustomID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GenreEngineSettings()
        activeGenre = try c.decodeIfPresent(GenreID.self, forKey: .activeGenre) ?? d.activeGenre
        autoLighting = try c.decodeIfPresent(Bool.self, forKey: .autoLighting) ?? d.autoLighting
        let rawProfiles = (try? c.decodeIfPresent([CustomGenreProfile].self, forKey: .customProfiles)) ?? []
        customProfiles = rawProfiles
        selectedCustomID = try? c.decodeIfPresent(UUID.self, forKey: .selectedCustomID)
    }

    public func sanitized() -> GenreEngineSettings {
        var g = self
        var seen = Set<UUID>()
        var clean: [CustomGenreProfile] = []
        for p in g.customProfiles {
            let s = p.sanitized()
            if !seen.contains(s.id), clean.count < CustomGenreProfile.maxProfiles {
                seen.insert(s.id)
                clean.append(s)
            }
        }
        g.customProfiles = clean
        if let sel = g.selectedCustomID, !seen.contains(sel) {
            g.selectedCustomID = clean.first?.id
        }
        if g.selectedCustomID == nil {
            g.selectedCustomID = clean.first?.id
        }
        return g
    }

    /// 当前选中的自定义 Profile（无则 nil）
    public var activeCustomProfile: CustomGenreProfile? {
        let g = sanitized()
        guard let id = g.selectedCustomID else { return g.customProfiles.first }
        return g.customProfiles.first(where: { $0.id == id }) ?? g.customProfiles.first
    }
}

// MARK: - 内置 Profile 预设

public enum GenreProfiles {

    // MARK: Tech House 2.0 调色板（用于 RED 引擎的色值覆盖）

    /// 2.0 的 Tech House 主色：Deep Blood Red / Dark Crimson / Scarlet / Hot Red / Lava Orange
    public static let techHousePalette = RedPaletteSettings(
        weights: (deep: 40, dark: 26, scarlet: 18, hot: 10, lava: 6),
        customHexes: [
            RedPalettePreset.deepBloodRed.rawValue: 0x10070A,
            RedPalettePreset.darkCrimson.rawValue: 0x4B0710,
            RedPalettePreset.scarletRed.rawValue: 0xAA1428,
            RedPalettePreset.hotRed.rawValue: 0xFF3146,
            RedPalettePreset.lavaOrange.rawValue: 0xFF784C,
        ]
    )

    /// 2.0 Tech House 调色板（供卡片 / 调色板说明展示）
    public static let techHouseColors: [GenreColor] = [
        GenreColor(name: "Deep Blood Red", hex: 0x10070A, weight: 40),
        GenreColor(name: "Dark Crimson", hex: 0x4B0710, weight: 26),
        GenreColor(name: "Scarlet", hex: 0xAA1428, weight: 18),
        GenreColor(name: "Hot Red", hex: 0xFF3146, weight: 10),
        GenreColor(name: "Lava Orange", hex: 0xFF784C, weight: 6),
    ]

    public static let reggaetonColors: [GenreColor] = [
        GenreColor(name: "Midnight Plum", hex: 0x150912, weight: 22),
        GenreColor(name: "Berry Red", hex: 0x57162D, weight: 30),
        GenreColor(name: "Deep Magenta", hex: 0xAB315F, weight: 10),
        GenreColor(name: "Coral Red", hex: 0xF06B5A, weight: 26),
        GenreColor(name: "Golden Amber", hex: 0xFFC078, weight: 12),
    ]

    public static let hipHopColors: [GenreColor] = [
        GenreColor(name: "Black", hex: 0x0A0A0C, weight: 30),
        GenreColor(name: "Dark Brown", hex: 0x27110E, weight: 22),
        GenreColor(name: "Burnt Red", hex: 0x7C321F, weight: 18),
        GenreColor(name: "Copper Amber", hex: 0xD58A45, weight: 16),
        GenreColor(name: "Warm White", hex: 0xF4D5AC, weight: 8),
        GenreColor(name: "Midnight Blue", hex: 0x172746, weight: 6),
    ]

    public static let afrobeatsColors: [GenreColor] = [
        GenreColor(name: "Deep Burgundy", hex: 0x1A0B0C, weight: 18),
        GenreColor(name: "Warm Red", hex: 0x70212B, weight: 24),
        GenreColor(name: "Magenta", hex: 0xBA447C, weight: 5),
        GenreColor(name: "Coral", hex: 0xD94F37, weight: 22),
        GenreColor(name: "Sunset Orange", hex: 0xF49A43, weight: 17),
        GenreColor(name: "Golden Yellow", hex: 0xFFD36E, weight: 14),
    ]

    public static let amapianoColors: [GenreColor] = [
        GenreColor(name: "Midnight", hex: 0x0D1020, weight: 30),
        GenreColor(name: "Plum", hex: 0x352744, weight: 26),
        GenreColor(name: "Violet", hex: 0x765184, weight: 18),
        GenreColor(name: "Warm Gold", hex: 0xC38A57, weight: 12),
        GenreColor(name: "Champagne", hex: 0xE9B981, weight: 14),
    ]

    public static let rnbColors: [GenreColor] = [
        GenreColor(name: "Midnight Purple", hex: 0x0B0A18, weight: 34),
        GenreColor(name: "Dark Plum", hex: 0x2D2044, weight: 26),
        GenreColor(name: "Muted Violet", hex: 0x664A7B, weight: 18),
        GenreColor(name: "Rose", hex: 0xA75D83, weight: 14),
        GenreColor(name: "Champagne White", hex: 0xE1B9AC, weight: 8),
    ]

    public static let edmPopColors: [GenreColor] = [
        GenreColor(name: "Midnight Blue", hex: 0x100D20, weight: 30),
        GenreColor(name: "Electric Violet", hex: 0x383078, weight: 24),
        GenreColor(name: "Deep Purple", hex: 0x754C9C, weight: 20),
        GenreColor(name: "Coral Pink", hex: 0xDA536E, weight: 14),
        GenreColor(name: "Warm White", hex: 0xFFE0BD, weight: 12),
    ]

    /// 内置风格的固定调色板
    public static func colors(for id: GenreID) -> [GenreColor] {
        switch id {
        case .techHouse: return techHouseColors
        case .reggaeton: return reggaetonColors
        case .hipHop: return hipHopColors
        case .afrobeats: return afrobeatsColors
        case .amapiano: return amapianoColors
        case .rnb: return rnbColors
        case .edmPop: return edmPopColors
        case .custom: return []
        }
    }

    // MARK: 运动预设

    static func motion(for id: GenreID) -> GenreMotion {
        switch id {
        case .techHouse: return techHouseMotion()
        case .reggaeton: return reggaetonMotion()
        case .hipHop: return hipHopMotion()
        case .afrobeats: return afrobeatsMotion()
        case .amapiano: return amapianoMotion()
        case .rnb: return rnbMotion()
        case .edmPop: return edmPopMotion()
        case .custom: return techHouseMotion()
        }
    }

    static func techHouseMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.018; m.colorSpread = 0.6; m.energyColorShift = 0.12
        m.flowSpeed = 0.055; m.waveCount = 3; m.flowDirection = .forward; m.tailLength = 0.55; m.flowStiffness = 0.55
        m.idleLevel = 0.10; m.idleFlow = 0.85; m.idleBreath = 0.35; m.idleBreathRate = 0.14; m.idleSpeedScale = 0.55
        m.grooveBase = 0.06; m.grooveFlow = 0.55; m.grooveBassWave = 0.30
        m.groovePulse = 0.55; m.pulsePattern = .centerOut; m.pulseDecay = 6.5; m.pulseWidth = 0.16; m.pulseElastic = 0.05
        m.grooveChase = 0.25; m.chaseCount = 2; m.chaseSpeed = 0.30; m.chaseSpan = 1.0; m.chaseDirection = .both
        m.grooveBreath = 0.22; m.grooveSparkle = 0.18; m.transientAccent = 0.0; m.darkGap = 0.0
        m.lowResponse = 1.0; m.vocalLift = 0.0
        m.buildGain = 0.40; m.buildSpeedUp = 0.9; m.breakLevel = 0.45; m.breakSpeed = 0.55
        m.impact = .crimsonBurst; m.impactStrength = 1.0; m.impactDuration = 2.2
        m.impactAccentIndex = 3; m.impactFlash = true; m.impactCooldown = 5.5
        return m
    }

    static func reggaetonMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.03; m.colorSpread = 0.7; m.energyColorShift = 0.16
        m.flowSpeed = 0.075; m.waveCount = 3; m.flowDirection = .alternate; m.tailLength = 0.5; m.flowStiffness = 0.45
        m.idleLevel = 0.09; m.idleFlow = 0.8; m.idleBreath = 0.3; m.idleBreathRate = 0.2; m.idleSpeedScale = 0.6
        m.grooveBase = 0.07; m.grooveFlow = 0.45; m.grooveBassWave = 0.40
        m.groovePulse = 0.62; m.pulsePattern = .stagger; m.pulseDecay = 5.5; m.pulseWidth = 0.22; m.pulseElastic = 0.55
        m.grooveChase = 0.35; m.chaseCount = 2; m.chaseSpeed = 0.28; m.chaseSpan = 0.30; m.chaseDirection = .both
        m.grooveBreath = 0.20; m.grooveSparkle = 0.12; m.transientAccent = 0.18; m.darkGap = 0.05
        m.lowResponse = 1.15; m.vocalLift = 0.08
        m.buildGain = 0.35; m.buildSpeedUp = 0.6; m.breakLevel = 0.50; m.breakSpeed = 0.50
        m.impact = .coralGoldLift; m.impactStrength = 0.95; m.impactDuration = 2.6
        m.impactAccentIndex = 4; m.impactFlash = false; m.impactCooldown = 5.0
        return m
    }

    static func hipHopMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.012; m.colorSpread = 0.5; m.energyColorShift = 0.10
        m.flowSpeed = 0.035; m.waveCount = 2; m.flowDirection = .forward; m.tailLength = 0.35; m.flowStiffness = 0.7
        m.idleLevel = 0.045; m.idleFlow = 0.5; m.idleBreath = 0.15; m.idleBreathRate = 0.1; m.idleSpeedScale = 0.4
        m.grooveBase = 0.025; m.grooveFlow = 0.12; m.grooveBassWave = 0.18
        m.groovePulse = 0.90; m.pulsePattern = .whole; m.pulseDecay = 13.0; m.pulseWidth = 0.30; m.pulseElastic = 0.0
        m.grooveChase = 0.12; m.chaseCount = 1; m.chaseSpeed = 0.50; m.chaseSpan = 0.22; m.chaseDirection = .both
        m.grooveBreath = 0.06; m.grooveSparkle = 0.05; m.transientAccent = 0.50; m.darkGap = 0.82
        m.lowResponse = 1.35; m.vocalLift = 0.0
        m.buildGain = 0.28; m.buildSpeedUp = 0.5; m.breakLevel = 0.35; m.breakSpeed = 0.45
        m.impact = .amberPunch; m.impactStrength = 1.15; m.impactDuration = 1.5
        m.impactAccentIndex = 4; m.impactFlash = true; m.impactCooldown = 4.5
        return m
    }

    static func afrobeatsMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.026; m.colorSpread = 0.7; m.energyColorShift = 0.35
        m.flowSpeed = 0.07; m.waveCount = 4; m.flowDirection = .forward; m.tailLength = 0.6; m.flowStiffness = 0.42
        m.idleLevel = 0.10; m.idleFlow = 0.85; m.idleBreath = 0.3; m.idleBreathRate = 0.16; m.idleSpeedScale = 0.55
        m.grooveBase = 0.08; m.grooveFlow = 0.62; m.grooveBassWave = 0.48
        m.groovePulse = 0.38; m.pulsePattern = .stagger; m.pulseDecay = 4.5; m.pulseWidth = 0.26; m.pulseElastic = 0.35
        m.grooveChase = 0.20; m.chaseCount = 2; m.chaseSpeed = 0.30; m.chaseSpan = 0.5; m.chaseDirection = .forward
        m.grooveBreath = 0.20; m.grooveSparkle = 0.12; m.transientAccent = 0.12; m.darkGap = 0.0
        m.lowResponse = 1.2; m.vocalLift = 0.06
        m.buildGain = 0.42; m.buildSpeedUp = 0.55; m.breakLevel = 0.48; m.breakSpeed = 0.55
        m.impact = .goldenRoll; m.impactStrength = 1.0; m.impactDuration = 3.2
        m.impactAccentIndex = 5; m.impactFlash = false; m.impactCooldown = 5.5
        return m
    }

    static func amapianoMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.015; m.colorSpread = 0.55; m.energyColorShift = 0.32
        m.flowSpeed = 0.038; m.waveCount = 2; m.flowDirection = .forward; m.tailLength = 0.82; m.flowStiffness = 0.22
        m.idleLevel = 0.085; m.idleFlow = 0.85; m.idleBreath = 0.30; m.idleBreathRate = 0.09; m.idleSpeedScale = 0.5
        m.grooveBase = 0.09; m.grooveFlow = 0.60; m.grooveBassWave = 0.55
        m.groovePulse = 0.22; m.pulsePattern = .whole; m.pulseDecay = 3.2; m.pulseWidth = 0.35; m.pulseElastic = 0.25
        m.grooveChase = 0.12; m.chaseCount = 1; m.chaseSpeed = 0.16; m.chaseSpan = 1.0; m.chaseDirection = .forward
        m.grooveBreath = 0.30; m.grooveSparkle = 0.02; m.transientAccent = 0.0; m.darkGap = 0.0
        m.lowResponse = 1.2; m.vocalLift = 0.0
        m.buildGain = 0.38; m.buildSpeedUp = 0.35; m.breakLevel = 0.55; m.breakSpeed = 0.60
        m.impact = .goldLift; m.impactStrength = 0.9; m.impactDuration = 3.8
        m.impactAccentIndex = 4; m.impactFlash = false; m.impactCooldown = 7.0
        return m
    }

    static func rnbMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.010; m.colorSpread = 0.5; m.energyColorShift = 0.12
        m.flowSpeed = 0.028; m.waveCount = 2; m.flowDirection = .forward; m.tailLength = 0.75; m.flowStiffness = 0.20
        m.idleLevel = 0.07; m.idleFlow = 0.70; m.idleBreath = 0.50; m.idleBreathRate = 0.08; m.idleSpeedScale = 0.5
        m.grooveBase = 0.07; m.grooveFlow = 0.55; m.grooveBassWave = 0.18
        m.groovePulse = 0.10; m.pulsePattern = .whole; m.pulseDecay = 2.6; m.pulseWidth = 0.5; m.pulseElastic = 0.0
        m.grooveChase = 0.0; m.chaseCount = 0; m.chaseSpeed = 0.0; m.chaseSpan = 1.0; m.chaseDirection = .forward
        m.grooveBreath = 0.45; m.grooveSparkle = 0.0; m.transientAccent = 0.05; m.darkGap = 0.0
        m.lowResponse = 0.6; m.vocalLift = 0.35
        m.buildGain = 0.16; m.buildSpeedUp = 0.15; m.breakLevel = 0.65; m.breakSpeed = 0.70
        m.impact = .roseBloom; m.impactStrength = 0.55; m.impactDuration = 4.4
        m.impactAccentIndex = 4; m.impactFlash = false; m.impactCooldown = 8.0
        return m
    }

    static func edmPopMotion() -> GenreMotion {
        var m = GenreMotion()
        m.paletteSaturation = 1.0
        m.colorDriftSpeed = 0.03; m.colorSpread = 0.7; m.energyColorShift = 0.2
        m.flowSpeed = 0.085; m.waveCount = 3; m.flowDirection = .forward; m.tailLength = 0.5; m.flowStiffness = 0.6
        m.idleLevel = 0.085; m.idleFlow = 0.75; m.idleBreath = 0.25; m.idleBreathRate = 0.15; m.idleSpeedScale = 0.55
        m.grooveBase = 0.06; m.grooveFlow = 0.55; m.grooveBassWave = 0.30
        m.groovePulse = 0.68; m.pulsePattern = .centerOut; m.pulseDecay = 7.5; m.pulseWidth = 0.20; m.pulseElastic = 0.1
        m.grooveChase = 0.45; m.chaseCount = 3; m.chaseSpeed = 0.42; m.chaseSpan = 1.0; m.chaseDirection = .both
        m.grooveBreath = 0.18; m.grooveSparkle = 0.30; m.transientAccent = 0.15; m.darkGap = 0.0
        m.lowResponse = 1.1; m.vocalLift = 0.05
        m.buildGain = 0.55; m.buildSpeedUp = 1.2; m.breakLevel = 0.42; m.breakSpeed = 0.55
        m.impact = .violetBurst; m.impactStrength = 1.05; m.impactDuration = 2.2
        m.impactAccentIndex = 4; m.impactFlash = true; m.impactCooldown = 5.0
        return m
    }

    // MARK: 组装 Profile

    /// 内置风格的完整 Profile。techHouse 的渲染走现有 RED 引擎（色彩换成 2.0 的五个红色）。
    public static func builtIn(_ id: GenreID) -> GenreProfile {
        let gid = id.isBuiltIn ? id : .techHouse
        var p = GenreProfile(id: gid, colors: colors(for: gid), motion: motion(for: gid))
        // 个别风格的整体亮度微调（保证 Groove 平均亮度在 0.13–0.26 区间，峰值仍能到 0.6–0.85）
        switch gid {
        case .edmPop: p.brightnessTrim = 0.86
        case .amapiano: p.brightnessTrim = 0.95
        default: break
        }
        p.displayName = gid.displayName
        p.summary = gid.summary
        p.keywords = gid.keywords
        return p
    }

    /// 全部七个内置 Profile
    public static let allBuiltIns: [GenreProfile] = GenreID.builtIns.map { builtIn($0) }

    /// 由自定义 Profile 生成完整 Profile：模板动态 × 用户颜色/参数
    public static func custom(_ c: CustomGenreProfile) -> GenreProfile {
        let s = c.sanitized()
        var m = motion(for: s.template)
        let ratioSum = max(s.primaryRatio + s.secondaryRatio + s.accentRatio, 0.001)
        let colors = [
            GenreColor(name: "主色", hex: s.primaryHex, weight: s.primaryRatio / ratioSum * 100),
            GenreColor(name: "辅助色", hex: s.secondaryHex, weight: s.secondaryRatio / ratioSum * 100),
            GenreColor(name: "强调色", hex: s.accentHex, weight: s.accentRatio / ratioSum * 100),
        ]
        m.flowSpeed *= s.flowSpeed
        m.idleSpeedScale *= min(max(s.flowSpeed, 0.5), 1.6)
        m.chaseSpeed *= s.flowSpeed
        m.tailLength = s.tailLength
        // 自定义的节拍灵敏度偏置到调色/响应上：由引擎乘到 sensitivity；这里把 lowResponse 固化
        m.lowResponse = s.lowResponse
        m.impactAccentIndex = 2
        // 强调色在自定义里是第 3 个颜色（下标 2）：脉冲与 Drop 的高亮都指向它
        var p = GenreProfile(id: .custom, colors: colors, motion: m)
        p.transitionSeconds = s.transitionSeconds
        p.brightnessTrim = s.brightness
        p.sensitivityScale = s.beatSensitivity
        p.customProfileID = s.id
        p.displayName = s.name
        p.summary = s.template.summary
        p.keywords = s.template.keywords
        return p
    }

    /// 根据当前设置返回应使用的 Profile
    public static func profile(for settings: GenreEngineSettings) -> GenreProfile {
        let s = settings.sanitized()
        if s.activeGenre == .custom {
            if let c = s.activeCustomProfile {
                return custom(c)
            }
            return custom(CustomGenreProfile())
        }
        return builtIn(s.activeGenre)
    }

    /// 仅用于 UI：把内置 Profile 的颜色列表返回（自定义需要传入自定义对象）
    public static func previewColors(settings: GenreEngineSettings) -> [GenreColor] {
        let s = settings.sanitized()
        if s.activeGenre == .custom {
            return s.activeCustomProfile?.colors ?? CustomGenreProfile().colors
        }
        return colors(for: s.activeGenre)
    }
}

// MARK: - 便捷初始化（Tech House 2.0 调色板）

private extension RedPaletteSettings {
    init(weights: (deep: Float, dark: Float, scarlet: Float, hot: Float, lava: Float), customHexes: [String: UInt32]) {
        self.init()
        self.deepBloodRed = weights.deep
        self.darkCrimson = weights.dark
        self.scarletRed = weights.scarlet
        self.hotRed = weights.hot
        self.lavaOrange = weights.lava
        self.darkMagenta = 0
        self.neonPink = 0
        self.warmWhite = 0
        self.customHexes = customHexes
        self.saturation = 1.0
        self.direction = .forward
    }
}
