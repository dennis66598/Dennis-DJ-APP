import SwiftUI
import DJLightEngineCore

// MARK: - DARK CRIMSON CLUB 主题

/// RED PSYCHEDELIC 视觉系统：暗黑打底、深红/猩红/炽红为主色，暖白只做文字与少量高亮。
enum Club {
    // 背景层
    static let bg = Color(hex: 0x090608)
    static let card = Color(hex: 0x151014)
    static let cardAlt = Color(hex: 0x201117)
    static let inset = Color(hex: 0x0D0709)

    // 红色系
    static let deepRed = Color(hex: 0x470009)
    static let crimson = Color(hex: 0x780014)
    static let mainRed = Color(hex: 0xB30C25)
    static let scarlet = Color(hex: 0xC60025)
    static let hotRed = Color(hex: 0xFF1737)
    static let ember = Color(hex: 0xFF562B)
    static let magenta = Color(hex: 0x8E174E)
    static let neonPink = Color(hex: 0xFF277D)
    static let warmWhite = Color(hex: 0xF4DADA)

    // 文字与描边
    static let textPrimary = Color(hex: 0xF4DADA)
    static let textSecondary = Color(hex: 0xF4DADA).opacity(0.60)
    static let textTertiary = Color(hex: 0xF4DADA).opacity(0.36)
    static let stroke = Color.white.opacity(0.07)
    static let strokeStrong = Color(hex: 0xB30C25).opacity(0.55)

    // 语义色（不引入第二套主色：在线=炽红，警告=炽橙，错误=霓虹粉，离线=灰）
    static let online = hotRed
    static let warn = ember
    static let error = neonPink
    static let off = Color(hex: 0x5B4F53)

    /// 从红系渐变（深红 → 炽红）
    static let redGradient = LinearGradient(
        colors: [Color(hex: 0x470009), Color(hex: 0xB30C25), Color(hex: 0xFF1737)],
        startPoint: .leading, endPoint: .trailing
    )

    static let hotGradient = LinearGradient(
        colors: [Color(hex: 0xB30C25), Color(hex: 0xFF1737), Color(hex: 0xFF562B)],
        startPoint: .leading, endPoint: .trailing
    )
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

func clubSceneColor(_ scene: RedScene) -> Color {
    switch scene {
    case .bloodFlow: return Club.crimson
    case .redPulse: return Club.scarlet
    case .acidTrance: return Club.magenta
    case .fireChaser: return Club.ember
    case .redDrop: return Club.hotRed
    case .inferno: return Club.hotRed
    case .darkAmbient: return Club.deepRed
    case .redBreathing: return Club.mainRed
    }
}

/// 16 进制字符串（用于调色板展示）
func hexString(_ hex: UInt32) -> String {
    String(format: "#%06X", hex)
}
