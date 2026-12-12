import SwiftUI

/// 全局配色。液态玻璃靠“内容透出来”，所以底色一定要深、要高饱和。
enum Palette {
    static let accent = Color(red: 0.34, green: 0.60, blue: 1.00)
    static let accentDeep = Color(red: 0.20, green: 0.38, blue: 0.95)
    static let mint = Color(red: 0.36, green: 0.92, blue: 0.80)
    static let violet = Color(red: 0.66, green: 0.46, blue: 1.00)
    static let amber = Color(red: 1.00, green: 0.76, blue: 0.38)
    static let rose = Color(red: 1.00, green: 0.48, blue: 0.62)

    static let canvasLight = Color(red: 0.94, green: 0.95, blue: 0.99)
    static let canvasDark = Color(red: 0.045, green: 0.05, blue: 0.09)

    /// 按 key 取主色（模型清单里用字符串存，避免 Codable 里塞颜色）
    static func tint(_ key: String) -> Color {
        switch key {
        case "violet": return violet
        case "mint": return mint
        case "amber": return amber
        case "rose": return rose
        case "accent": return accent
        default: return accent
        }
    }

    /// 由任意字符串稳定地挑一个色，用于会话头像
    static func tint(hashOf text: String) -> Color {
        let palette: [Color] = [accent, violet, mint, amber, rose]
        var h = 5381
        for scalar in text.unicodeScalars {
            h = (h &* 33) &+ Int(scalar.value)
        }
        return palette[abs(h) % palette.count]
    }
}

extension View {
    /// 统一圆角裁切 + 连续曲率。
    func glassClip(_ radius: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
