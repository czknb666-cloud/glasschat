import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// 全局配色。
///
/// 取向：**系统原生**。
/// 不用霓虹渐变、不用发光、不用会动的背景——颜色全部取自 iOS 系统色板，
/// 深浅色自动适配，观感接近「备忘录 / 信息 / 设置」这类系统 App。
enum Palette {
    static let accent = Color(uiColor: .systemBlue)
    static let violet = Color(uiColor: .systemIndigo)
    static let mint = Color(uiColor: .systemGreen)
    static let amber = Color(uiColor: .systemOrange)
    static let rose = Color(uiColor: .systemRed)
    static let teal = Color(uiColor: .systemTeal)
    static let pink = Color(uiColor: .systemPink)
    static let purple = Color(uiColor: .systemPurple)

    /// 页面底色（分组列表底）
    static var background: Color { Color(uiColor: .systemGroupedBackground) }
    /// 卡片底
    static var card: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    /// 分隔线
    static var separator: Color { Color(uiColor: .separator) }

    /// 按 key 取主色
    static func tint(_ key: String) -> Color {
        switch key {
        case "violet": return violet
        case "mint": return mint
        case "amber": return amber
        case "rose": return rose
        case "teal": return teal
        case "pink": return pink
        default: return accent
        }
    }

    /// 由任意字符串稳定地挑一个系统色，用于会话头像
    static func tint(hashOf text: String) -> Color {
        let palette: [Color] = [accent, violet, mint, amber, teal, pink]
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

// MARK: - 背景

/// 静态系统底色：没有极光、没有动画、没有模糊光斑。
struct AppBackground: View {
    var body: some View {
        ZStack {
            Palette.background
            LinearGradient(
                colors: [
                    Color(uiColor: .systemBackground).opacity(0.85),
                    Palette.background.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }
}
