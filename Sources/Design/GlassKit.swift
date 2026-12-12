import SwiftUI

// MARK: - 液态玻璃

/// 液态玻璃底板。
///
/// - iOS 26 / Xcode 26 编译时使用系统原生 `glassEffect`：真实折射、边缘高光、
///   随滚动内容实时变形，和系统控件同一套材质。
/// - 老 SDK 编译时退化为「超薄材质 + 描边 + 顶部高光」的等效视觉，
///   接口完全一致，上层代码不需要任何分支。
struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 26
    var tint: Color = .clear
    var interactive: Bool = false

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2) && !LEGACY_GLASS
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    #if compiler(>=6.2) && !LEGACY_GLASS
    @available(iOS 26.0, *)
    private var glass: Glass {
        tint == .clear ? .regular : .regular.tint(tint)
    }
    #endif

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    if tint != .clear {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(0.20))
                    }
                    // 顶部高光
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.55), .white.opacity(0.06), .white.opacity(0.18)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 18, x: 0, y: 10)
            .shadow(color: .black.opacity(0.10), radius: 3, x: 0, y: 1)
    }
}

extension View {
    func glassSurface(_ radius: CGFloat = 26, tint: Color = .clear, interactive: Bool = false) -> some View {
        modifier(GlassSurface(cornerRadius: radius, tint: tint, interactive: interactive))
    }
}

// MARK: - 玻璃按钮

struct GlassButtonStyle: ButtonStyle {
    var tint: Color = .clear
    var radius: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
            .glassSurface(radius, tint: tint, interactive: true)
    }
}

extension ButtonStyle where Self == GlassButtonStyle {
    static func glass(_ tint: Color = .clear, radius: CGFloat = 20) -> GlassButtonStyle {
        GlassButtonStyle(tint: tint, radius: radius)
    }
}

/// 圆形玻璃图标按钮（工具栏、悬浮操作都用它）。
struct GlassIconButton: View {
    let systemName: String
    var size: CGFloat = 38
    var tint: Color = .clear
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.glass(tint, radius: size / 2))
    }
}

// MARK: - 标签 / 状态点

struct CapsuleTag: View {
    let text: String
    var color: Color = Palette.accent
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.16), in: Capsule())
    }
}

struct PulseDot: View {
    var color: Color = Palette.mint
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .overlay(
                Circle()
                    .stroke(color.opacity(0.6), lineWidth: 1)
                    .scaleEffect(on ? 2.4 : 1)
                    .opacity(on ? 0 : 0.9)
            )
            .onAppear {
                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { on = true }
            }
    }
}
