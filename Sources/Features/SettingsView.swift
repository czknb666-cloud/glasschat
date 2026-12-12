import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var store: ChatStore
    @StateObject private var library = ModelLibrary.shared

    @State private var editingProvider: ProviderProfile?
    @State private var showNewProvider = false
    @State private var showClearConfirm = false
    @State private var showAuth = false
    @StateObject private var auth = AuthStore.shared
    @StateObject private var updater = UpdateChecker.shared
    @State private var updateResult: String?
    @State private var showUpdateSheet = false

    private var onDeviceStatus: (available: Bool, text: String) { LocalBackends.appleOnDevice }
    private var installedLocalModels: [LocalModel] {
        LocalModelCatalog.all.filter { library.isInstalled($0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 18) {
                        header
                        accountBlock
                        providerBlock
                        defaultBlock
                        appearanceBlock
                        storageBlock
                        aboutBlock
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showUpdateSheet) {
                if let info = updater.latest {
                    UpdateSheet(info: info,
                                currentVersion: UpdateChecker.currentVersion,
                                currentBuild: UpdateChecker.currentBuild,
                                onLater: { updater.dismiss() })
                }
            }
            .sheet(item: $editingProvider) { p in
                ProviderEditorView(profile: p) { saved in
                    settings.upsert(saved)
                }
            }
            .sheet(isPresented: $showNewProvider) {
                ProviderEditorView(profile: nil) { saved in
                    settings.upsert(saved)
                    settings.settings.defaultTarget = .remote(providerID: saved.id)
                }
            }
            .confirmationDialog("删除全部对话记录？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("全部删除", role: .destructive) {
                    store.deleteAll()
                    store.show("已清空全部对话", isError: false)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只删除本机记录，不可恢复。")
            }
        }
    }

    // MARK: 头

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("设置")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("所有数据、密钥只保存在本机沙盒。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 账号

    private var accountBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("账号", "登录后对话同步到自己的服务器")

            Button {
                showAuth = true
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Palette.accent.opacity(0.16))
                        Image(systemName: auth.isLoggedIn ? "person.fill.checkmark" : "person.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.accent)
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(auth.isLoggedIn ? (auth.user?.email ?? "已登录") : "未登录")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(auth.isConfigured ? auth.serverURL : "还没填服务器地址")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(auth.isLoggedIn ? "管理" : "登录")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.accent)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            if auth.isLoggedIn {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.mint)
                    Text("已连接到光语账号服务")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(auth.serverURL.replacingOccurrences(of: "https://", with: ""))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
            }

            if let error = auth.error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.rose)
                    .padding(.horizontal, 4)
            }
            if let info = auth.info {
                Text(info)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.mint)
                    .padding(.horizontal, 4)
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
    }

    // MARK: 服务商

    private var providerBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("服务商", "点一条编辑地址、Key、模型")

            ForEach(settings.providers) { p in
                Button {
                    editingProvider = p
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: p.isLAN ? "wifi.router" : "cloud.fill")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 32, height: 32)
                            .background(Palette.accent.opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(p.name)
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                if p.apiKey.isEmpty && !p.isLAN {
                                    CapsuleTag(text: "缺 Key", color: Palette.amber, icon: "key")
                                }
                            }
                            Text(p.model)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface(20)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { editingProvider = p } label: { Label("编辑", systemImage: "pencil") }
                    Button(role: .destructive) {
                        settings.remove(p)
                    } label: { Label("删除", systemImage: "trash") }
                }
            }

            HStack(spacing: 10) {
                Button {
                    showNewProvider = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus")
                        Text("空白新建")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .glassSurface(18)
                }
                .buttonStyle(.plain)

                Menu {
                    ForEach(ProviderProfile.presets) { p in
                        Button(p.name) {
                            var copy = p
                            copy.id = UUID()
                            settings.upsert(copy)
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "square.stack.3d.up")
                        Text("从预置添加")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .glassSurface(18)
                }
            }
        }
    }

    // MARK: 默认模型

    private var defaultBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("默认模型", nil)

            Menu {
                ForEach(settings.providers) { p in
                    Button("\(p.name) · \(p.model)") {
                        settings.settings.defaultTarget = .remote(providerID: p.id)
                    }
                }
                Button("Apple 端侧模型") {
                    settings.settings.defaultTarget = .appleOnDevice
                }
                .disabled(!onDeviceStatus.available)

                ForEach(installedLocalModels) { m in
                    Button("\(m.shortName) · 本地") {
                        settings.settings.defaultTarget = .localFile(modelID: m.id)
                    }
                }
                Divider()
                Button("清除选择") {
                    settings.settings.defaultTarget = nil
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(settings.displayName(for: settings.resolvedDefaultTarget()))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)
                        Text(settings.subtitle(for: settings.resolvedDefaultTarget()))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(20)
            }
        }
    }

    // MARK: 外观

    private var appearanceBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("外观", "液态玻璃会跟随系统深浅色")

            HStack(spacing: 8) {
                ForEach(AppAppearance.allCases) { item in
                    Button {
                        settings.settings.appearance = item
                        Haptics.tap()
                    } label: {
                        Text(item.label)
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(settings.settings.appearance == item ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background {
                                Capsule().fill(
                                    settings.settings.appearance == item
                                        ? AnyShapeStyle(LinearGradient(colors: [Palette.accent, Palette.accent],
                                                                       startPoint: .leading, endPoint: .trailing))
                                        : AnyShapeStyle(Color.clear)
                                )
                            }
                            .overlay(
                                Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .glassSurface(24)
        }
    }

    // MARK: 存储

    private var storageBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("存储", nil)

            infoRow("对话数量", "\(store.conversations.count)")
            infoRow("本地模型占用", Format.bytes(library.diskUsage))
            infoRow("推理引擎", LocalBackends.llamaRuntime ? "已内置" : "未内置")

            Button(role: .destructive) {
                showClearConfirm = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                    Text("清空全部对话")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(Palette.rose)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(18)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 关于

    private var aboutBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("关于", nil)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(Palette.accent)
                    Text("光语 GlassChat")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Spacer()
                    Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text("本地优先的 AI 对话客户端：支持任意 OpenAI 协议服务商、Apple 端侧模型、以及自下载的 GGUF 本地模型。界面适配 iOS 26 液态玻璃。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().opacity(0.4)

                Button {
                    Task {
                        updateResult = await updater.checkManually()
                        if updater.hasUpdate { showUpdateSheet = true }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if updater.checking {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 12, weight: .medium))
                        }
                        Text("检查更新")
                            .font(.system(size: 13.5, weight: .medium))
                        Spacer(minLength: 0)
                        Text("build \(UpdateChecker.currentBuild)")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                .disabled(updater.checking)

                if let updateResult {
                    Text(updateResult)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(20)
        }
    }

    // MARK: 小组件

    private func blockTitle(_ title: String, _ note: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
            if let note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(16)
    }
}
