import SwiftUI

enum AppTab: Hashable {
    case chats
    case models
    case settings
}

struct RootTabView: View {
    @EnvironmentObject private var store: ChatStore
    @EnvironmentObject private var settings: SettingsStore
    @State private var tab: AppTab = .chats
    @State private var showQuickStart = false

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                ChatListView()
                    .tag(AppTab.chats)
                    .tabItem { Label("对话", systemImage: "bubble.left.and.text.bubble.right.fill") }

                ModelsView()
                    .tag(AppTab.models)
                    .tabItem { Label("模型", systemImage: "cpu.fill") }

                SettingsView()
                    .tag(AppTab.settings)
                    .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
            }
            .tint(Palette.accent)

            // 全局提示条
            VStack {
                if let banner = store.banner {
                    BannerView(banner: banner)
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: store.banner)
        }
        .onAppear {
            if settings.resolvedDefaultTarget() == nil {
                showQuickStart = true
            }
        }
        .sheet(isPresented: $showQuickStart) {
            QuickStartView()
        }
    }
}

struct BannerView: View {
    let banner: ChatStore.Banner

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(banner.isError ? Palette.amber : Palette.mint)
            Text(banner.text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassSurface(18, tint: banner.isError ? Palette.rose : Palette.mint)
    }
}

/// 首次启动引导：二选一，要么填 key，要么用端侧 / 下载本地模型。
struct QuickStartView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: SettingsStore

    private var onDevice: (available: Bool, text: String) { LocalBackends.appleOnDevice }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("欢迎使用光语")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                        Text("两种方式接入大模型，随时可以换。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 28)

                    choiceCard(
                        icon: "cpu",
                        title: "Apple 端侧模型",
                        subtitle: onDevice.available
                            ? "已可用 · 完全离线、不联网、不花钱"
                            : onDevice.text,
                        tint: Palette.violet,
                        enabled: onDevice.available
                    ) {
                        settings.settings.defaultTarget = .appleOnDevice
                        settings.flush()
                        dismiss()
                    }

                    choiceCard(
                        icon: "cloud.fill",
                        title: "第三方服务商（OpenAI 协议）",
                        subtitle: "OpenAI / DeepSeek / 月之暗面 / 硅基流动 / Ollama 等",
                        tint: Palette.accent,
                        enabled: true
                    ) {
                        settings.settings.providers = ProviderProfile.presets
                        settings.flush()
                        dismiss()
                    }

                    choiceCard(
                        icon: "arrow.down.circle.fill",
                        title: "下载本地模型",
                        subtitle: LocalBackends.llamaHint,
                        tint: Palette.mint,
                        enabled: true
                    ) {
                        dismiss()
                    }

                    Text("提示：填好服务商后，在「模型」页点一下即可设为默认。密钥只存在本机 App 沙盒内。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func choiceCard(icon: String, title: String, subtitle: String, tint: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(24, tint: enabled ? tint : .clear)
            .opacity(enabled ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
