import Foundation

// MARK: - RED PSYCHEDELIC 预设色

/// 统一红灯调色板的 8 个预设色。所有灯光场景都只从这里取色。
public enum RedPalettePreset: String, CaseIterable, Codable, Sendable {
    case deepBloodRed
    case darkCrimson
    case scarletRed
    case hotRed
    case lavaOrange
    case darkMagenta
    case neonPink
    case warmWhite

    public var displayName: String {
        switch self {
        case .deepBloodRed: return "DEEP BLOOD RED"
        case .darkCrimson: return "DARK CRIMSON"
        case .scarletRed: return "SCARLET RED"
        case .hotRed: return "HOT RED"
        case .lavaOrange: return "LAVA ORANGE"
        case .darkMagenta: return "DARK MAGENTA"
        case .neonPink: return "NEON PINK"
        case .warmWhite: return "WARM WHITE"
        }
    }

    public var hex: UInt32 {
        switch self {
        case .deepBloodRed: return 0x470009
        case .darkCrimson: return 0x780014
        case .scarletRed: return 0xC60025
        case .hotRed: return 0xFF1737
        case .lavaOrange: return 0xFF562B
        case .darkMagenta: return 0x8E174E
        case .neonPink: return 0xFF277D
        case .warmWhite: return 0xF4DADA
        }
    }

    public var hexString: String {
        String(format: "#%06X", hex)
    }

    public var rgb: RGB {
        RGB(hex: hex)
    }
}

extension RGB {
    /// 0xRRGGBB → RGB(0..1)
    public init(hex: UInt32) {
        self.init(
            r: Float((hex >> 16) & 0xFF) / 255.0,
            g: Float((hex >> 8) & 0xFF) / 255.0,
            b: Float(hex & 0xFF) / 255.0
        )
    }

    /// 相对亮度（Rec.709）
    public var luminance: Float {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// 按系数缩放饱和度（0 → 灰度，1 → 原色，>1 → 更浓郁），保持明度 V 不变。
    public func withSaturation(_ k: Float) -> RGB {
        let mx = max(r, max(g, b))
        let mn = min(r, min(g, b))
        if mx <= 1e-6 { return RGB(r: 0, g: 0, b: 0) }
        if mx - mn <= 1e-6 { return self } // 已无彩度
        let s = (mx - mn) / mx
        let ns = min(max(s * k, 0), 1)
        let d = mx - mn
        var h: Float
        if mx == r {
            h = (g - b) / d
            if g < b { h += 6 }
        } else if mx == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h /= 6
        return RGB.hsv(h, ns, mx)
    }
}

// MARK: - 调色板参数

/// 渐变方向：作用于空间坐标 x → 颜色环位置 的映射。
public enum GradientDirection: String, CaseIterable, Codable, Sendable {
    case forward
    case reverse
    case mirrored

    public var displayName: String {
        switch self {
        case .forward: return "正向 →"
        case .reverse: return "反向 ←"
        case .mirrored: return "镜像对称"
        }
    }
}

/// 用户可调的颜色比例（0–100）与饱和度 / 渐变方向。
public struct RedPaletteSettings: Codable, Equatable, Sendable {
    public var deepBloodRed: Float = 34
    public var darkCrimson: Float = 24
    public var scarletRed: Float = 18
    public var hotRed: Float = 12
    public var lavaOrange: Float = 6
    public var darkMagenta: Float = 4
    public var neonPink: Float = 1
    public var warmWhite: Float = 1

    /// 调色板自身的饱和度倍率（1 = 原色）
    public var saturation: Float = 1.0
    public var direction: GradientDirection = .forward
    /// 可选色值覆盖（key = RedPalettePreset.rawValue，value = 0xRRGGBB）。
    /// 2.0 的 Tech House Profile 用它把 1.0 的红色色值映射到 2.0 指定的五个红色；
    /// 为空时完全沿用 1.0 预设色（旧配置兼容）。
    public var customHexes: [String: UInt32] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case deepBloodRed, darkCrimson, scarletRed, hotRed, lavaOrange, darkMagenta, neonPink, warmWhite, saturation, direction, customHexes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RedPaletteSettings()
        deepBloodRed = try c.decodeIfPresent(Float.self, forKey: .deepBloodRed) ?? d.deepBloodRed
        darkCrimson = try c.decodeIfPresent(Float.self, forKey: .darkCrimson) ?? d.darkCrimson
        scarletRed = try c.decodeIfPresent(Float.self, forKey: .scarletRed) ?? d.scarletRed
        hotRed = try c.decodeIfPresent(Float.self, forKey: .hotRed) ?? d.hotRed
        lavaOrange = try c.decodeIfPresent(Float.self, forKey: .lavaOrange) ?? d.lavaOrange
        darkMagenta = try c.decodeIfPresent(Float.self, forKey: .darkMagenta) ?? d.darkMagenta
        neonPink = try c.decodeIfPresent(Float.self, forKey: .neonPink) ?? d.neonPink
        warmWhite = try c.decodeIfPresent(Float.self, forKey: .warmWhite) ?? d.warmWhite
        saturation = try c.decodeIfPresent(Float.self, forKey: .saturation) ?? d.saturation
        direction = try c.decodeIfPresent(GradientDirection.self, forKey: .direction) ?? d.direction
        customHexes = (try? c.decodeIfPresent([String: UInt32].self, forKey: .customHexes)) ?? [:]
    }

    /// 某个预设色在当前设置下的实际 RGB（有合法覆盖时用覆盖色）。
    public func color(for preset: RedPalettePreset) -> RGB {
        if let hex = customHexes[preset.rawValue], hex <= 0xFFFFFF {
            return RGB(hex: hex & 0xFFFFFF)
        }
        return preset.rgb
    }

    public static func defaultWeight(for preset: RedPalettePreset) -> Float {
        let d = RedPaletteSettings()
        switch preset {
        case .deepBloodRed: return d.deepBloodRed
        case .darkCrimson: return d.darkCrimson
        case .scarletRed: return d.scarletRed
        case .hotRed: return d.hotRed
        case .lavaOrange: return d.lavaOrange
        case .darkMagenta: return d.darkMagenta
        case .neonPink: return d.neonPink
        case .warmWhite: return d.warmWhite
        }
    }

    public func weight(for preset: RedPalettePreset) -> Float {
        switch preset {
        case .deepBloodRed: return deepBloodRed
        case .darkCrimson: return darkCrimson
        case .scarletRed: return scarletRed
        case .hotRed: return hotRed
        case .lavaOrange: return lavaOrange
        case .darkMagenta: return darkMagenta
        case .neonPink: return neonPink
        case .warmWhite: return warmWhite
        }
    }

    public mutating func setWeight(_ value: Float, for preset: RedPalettePreset) {
        let v = min(max(value, 0), 100)
        switch preset {
        case .deepBloodRed: deepBloodRed = v
        case .darkCrimson: darkCrimson = v
        case .scarletRed: scarletRed = v
        case .hotRed: hotRed = v
        case .lavaOrange: lavaOrange = v
        case .darkMagenta: darkMagenta = v
        case .neonPink: neonPink = v
        case .warmWhite: warmWhite = v
        }
    }

    public var totalWeight: Float {
        RedPalettePreset.allCases.reduce(0) { $0 + max(weight(for: $1), 0) }
    }

    public func sanitized() -> RedPaletteSettings {
        var s = self
        for p in RedPalettePreset.allCases {
            s.setWeight(weight(for: p), for: p)
        }
        s.saturation = min(max(s.saturation, 0), 1.5)
        // 只保留已知预设的色值覆盖，并屏蔽到 24 位 RGB
        var clean: [String: UInt32] = [:]
        for (k, v) in s.customHexes where RedPalettePreset(rawValue: k) != nil {
            clean[k] = v & 0xFFFFFF
        }
        s.customHexes = clean
        return s
    }

    /// 相对默认权重的倍率（用于场景里紫/橙/白等点缀色配比的缩放），clamp 到 0...2.5
    public func weightFactor(for preset: RedPalettePreset) -> Float {
        let d = RedPaletteSettings.defaultWeight(for: preset)
        guard d > 0.0001 else { return 1 }
        return min(max(max(weight(for: preset), 0) / d, 0), 2.5)
    }
}

// MARK: - 调色板引擎

/// 环形调色板的一个锚点。
public struct PaletteStop: Equatable, Sendable {
    public var preset: RedPalettePreset
    public var color: RGB
    /// 归一化权重（总和 = 1）
    public var weight: Float
    /// 该颜色在 0..1 颜色环上的中心位置
    public var center: Float
}

/// 统一 Color Palette Engine：加权环形插值 + 饱和度映射 + 方向映射。
public enum RedPalette {

    /// 颜色环顺序（决定相邻色的混合关系）：
    /// 深红 → 暗猩红 → 猩红 → 炽红 → 熔岩橙 → 暖白 → 紫红 → 霓虹粉 → 回深红
    public static let ringOrder: [RedPalettePreset] = [
        .deepBloodRed, .darkCrimson, .scarletRed, .hotRed,
        .lavaOrange, .warmWhite, .darkMagenta, .neonPink,
    ]

    /// 生成归一化颜色环锚点。权重全为 0 时回退默认比例。
    public static func stops(_ settings: RedPaletteSettings) -> [PaletteStop] {
        let s = settings.sanitized()
        var items: [(RedPalettePreset, Float)] = []
        var total: Float = 0
        for p in ringOrder {
            let w = max(s.weight(for: p), 0)
            if w > 0.0001 {
                items.append((p, w))
                total += w
            }
        }
        if items.isEmpty {
            items = ringOrder.map { ($0, RedPaletteSettings.defaultWeight(for: $0)) }
            total = items.reduce(0) { $0 + $1.1 }
        }
        var out: [PaletteStop] = []
        out.reserveCapacity(items.count)
        var acc: Float = 0
        for (p, w) in items {
            let nw = w / total
            out.append(PaletteStop(preset: p, color: s.color(for: p), weight: nw, center: acc + nw / 2))
            acc += nw
        }
        return out
    }

    /// 空间/相位位置 → 颜色环位置（按渐变方向映射）。
    @inline(__always)
    public static func mapPosition(_ raw: Float, direction: GradientDirection) -> Float {
        switch direction {
        case .forward:
            return raw
        case .reverse:
            return 1 - raw
        case .mirrored:
            let f = raw - floor(raw)
            return f < 0.5 ? f * 2 : (1 - f) * 2
        }
    }

    /// 按颜色环位置取色（环形平滑插值 + 饱和度缩放）。
    public static func color(at position: Float, stops: [PaletteStop], saturation: Float) -> RGB {
        guard !stops.isEmpty else { return .black }
        let p = position - floor(position)
        let n = stops.count
        if n == 1 {
            return stops[0].color.withSaturation(saturation)
        }
        // 找到 p 所在的区间，跨 1.0 回绕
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
        t = t * t * (3 - 2 * t) // smoothstep
        let c = RGB.lerp(lower.color, upper.color, t)
        return c.withSaturation(saturation)
    }

    /// 便捷入口：位置 + 完整调色板设置。
    public static func color(at position: Float, settings: RedPaletteSettings) -> RGB {
        let s = settings.sanitized()
        return color(
            at: mapPosition(position, direction: s.direction),
            stops: stops(s),
            saturation: s.saturation
        )
    }

    /// 单色（应用饱和度），用于点缀色。
    @inline(__always)
    public static func flat(_ preset: RedPalettePreset, saturation: Float) -> RGB {
        preset.rgb.withSaturation(saturation)
    }
}