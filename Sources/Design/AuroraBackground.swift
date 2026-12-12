import SwiftUI

/// 底层极光背景。玻璃面板必须有东西可以“透”，否则看不出液态质感。
struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme
    @State private var phase: CGFloat = 0
    @State private var drift: CGFloat = 0

    private var isDark: Bool { scheme == .dark }

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            ZStack {
                LinearGradient(
                    colors: isDark
                        ? [Palette.canvasDark, Color(red: 0.07, green: 0.06, blue: 0.14), Color.black]
                        : [Palette.canvasLight, Color(red: 0.90, green: 0.92, blue: 1.0), Color.white],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                blob(color: Palette.accentDeep, size: w * 0.95, x: w * (0.18 + 0.08 * drift), y: h * 0.12)
                    .opacity(isDark ? 0.75 : 0.42)
                blob(color: Palette.violet, size: w * 0.80, x: w * (0.86 - 0.10 * drift), y: h * 0.24)
                    .opacity(isDark ? 0.55 : 0.32)
                blob(color: Palette.mint, size: w * 0.62, x: w * (0.30 + 0.12 * phase), y: h * 0.80)
                    .opacity(isDark ? 0.34 : 0.24)
                blob(color: Palette.rose, size: w * 0.70, x: w * (0.88 - 0.06 * phase), y: h * 0.88)
                    .opacity(isDark ? 0.30 : 0.20)

                NoiseOverlay()
                    .opacity(isDark ? 0.06 : 0.04)
                    .blendMode(.overlay)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { phase = 1 }
            withAnimation(.easeInOut(duration: 26).repeatForever(autoreverses: true)) { drift = 1 }
        }
        .allowsHitTesting(false)
    }

    private func blob(color: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color, color.opacity(0.35), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: size / 2
                )
            )
            .frame(width: size, height: size)
            .position(x: x, y: y)
            .blur(radius: size * 0.08)
    }
}

/// 确定性噪点层：位置由哈希决定，每帧一致，不会闪。
struct NoiseOverlay: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 11
            var y: CGFloat = 0
            var row = 0
            while y < size.height {
                var x: CGFloat = 0
                var col = 0
                while x < size.width {
                    let h = hash(row &* 73856093 ^ col &* 19349663)
                    if h & 3 == 0 {
                        let r = 0.4 + CGFloat(h % 9) / 10.0
                        context.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                            with: .color(.white.opacity(0.12 + Double(h % 5) * 0.07))
                        )
                    }
                    x += step
                    col += 1
                }
                y += step
                row += 1
            }
        }
        .allowsHitTesting(false)
    }

    private func hash(_ value: Int) -> Int {
        var v = value &* 2654435761
        v = (v ^ (v >> 13)) &* 1274126177
        return abs(v ^ (v >> 16))
    }
}
