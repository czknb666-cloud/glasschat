import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var library = ModelLibrary.shared
    @State private var showProviderSheet = false
    @State private var showDeleteConfirm: LocalModel?

    private var onDevice: (available: Bool, text: String) { LocalBackends.appleOnDevice }

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()

                ScrollView {
                    VStack(spacing: 18) {
                        header
                        onDeviceCard
                        localSection
                        providerSection
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        library.refreshInstalled()
                        Haptics.tap()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .sheet(isPresented: $showProviderSheet) {
                ProviderEditorView(profile: nil) { saved in
                    settings.upsert(saved)
                    settings.settings.defaultTarget = .remote(providerID: saved.id)
                }
            }
            .confirmationDialog(
                "删除本地模型？",
                isPresented: Binding(get: { showDeleteConfirm != nil },
                                     set: { if !$0 { showDeleteConfirm = nil } }),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let m = showDeleteConfirm { library.delete(m) }
                    showDeleteConfirm = nil
                }
                Button("取消", role: .cancel) { showDeleteConfirm = nil }
            } message: {
                Text("会从设备上移除模型文件，释放空间。")
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("模型")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("三种后端：系统端侧、本地 GGUF、第三方服务商。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 端侧

    private var onDeviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.violet)
                    .frame(width: 40, height: 40)
                    .background(Palette.violet.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("Apple 端侧模型")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(onDevice.available ? "离线、免费、不上传任何数据" : onDevice.text)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                CapsuleTag(text: onDevice.available ? "可用" : "不可用",
                           color: onDevice.available ? Palette.mint : Palette.amber,
                           icon: onDevice.available ? "checkmark" : "exclamationmark")
            }

            if onDevice.available {
                Button {
                    settings.settings.defaultTarget = .appleOnDevice
                    settings.flush()
                    Haptics.success()
                } label: {
                    Text(isCurrent(.appleOnDevice) ? "当前默认" : "设为默认模型")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            LinearGradient(colors: [Palette.violet, Palette.accent],
                                           startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            } else {
                Text("需要 iOS 26 及以上系统 + 支持 Apple Intelligence 的机型（A17 Pro / M 系列及更新）。")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(26, tint: onDevice.available ? Palette.violet : .clear)
    }

    // MARK: 本地模型

    private var localSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("本地模型", note: LocalBackends.llamaHint)

            ForEach(LocalModelCatalog.all) { model in
                localRow(model)
            }

            if library.diskUsage > 0 {
                HStack {
                    Text("本地模型占用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Format.bytes(library.diskUsage))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func localRow(_ model: LocalModel) -> some View {
        let installed = library.isInstalled(model)
        let active = library.isActive(model)
        let progress = library.progress[model.id] ?? 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: installed ? "checkmark.seal.fill" : "cube.box")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(installed ? Palette.mint : Palette.accent)
                    .frame(width: 38, height: 38)
                    .background((installed ? Palette.mint : Palette.accent).opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(model.shortName)
                            .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                        CapsuleTag(text: model.params, color: Palette.accent)
                        CapsuleTag(text: model.quantization, color: Palette.mint)
                    }
                    Text("\(model.author) · \(Format.bytes(model.approxBytes)) · \(model.contextNote)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(model.note)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            if active {
                VStack(alignment: .leading, spacing: 5) {
                    ProgressView(value: max(0.01, progress))
                        .tint(Palette.accent)
                    HStack {
                        Text("\(Int(progress * 100))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Format.speed(library.speed[model.id] ?? 0))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let failure = library.failures[model.id] {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(Palette.rose)
            }

            HStack(spacing: 10) {
                if active {
                    Button("取消") { library.cancel(model) }
                        .buttonStyle(.glass(Palette.rose, radius: 16))
                        .controlSize(.small)
                } else if installed {
                    Button(isCurrent(.localFile(modelID: model.id)) ? "当前默认" : "设为默认") {
                        settings.settings.defaultTarget = .localFile(modelID: model.id)
                        settings.flush()
                        Haptics.success()
                    }
                    .buttonStyle(.glass(Palette.mint, radius: 16))
                    .controlSize(.small)

                    Button("删除") { showDeleteConfirm = model }
                        .buttonStyle(.glass(.clear, radius: 16))
                        .controlSize(.small)
                } else {
                    Button("下载") { library.download(model) }
                        .buttonStyle(.glass(Palette.accent, radius: 16))
                        .controlSize(.small)
                }
                Spacer(minLength: 0)
                if !installed && !active {
                    Text("约 \(Format.bytes(model.approxBytes))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(24, tint: installed ? Palette.mint : .clear)
    }

    // MARK: 服务商

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("第三方服务商", note: "OpenAI 兼容协议，可自建网关")

            ForEach(settings.providers) { p in
                HStack(spacing: 12) {
                    Image(systemName: p.isLAN ? "wifi.router" : "cloud.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 34, height: 34)
                        .background(Palette.accent.opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Text(p.model)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)

                    if isCurrent(.remote(providerID: p.id)) {
                        CapsuleTag(text: "默认", color: Palette.mint)
                    } else if p.apiKey.isEmpty && !p.isLAN {
                        CapsuleTag(text: "缺 Key", color: Palette.amber, icon: "key")
                    } else {
                        Button("设默认") {
                            settings.settings.defaultTarget = .remote(providerID: p.id)
                            settings.flush()
                        }
                        .buttonStyle(.glass(.clear, radius: 14))
                        .controlSize(.small)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(20)
            }

            Button {
                showProviderSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                    Text("添加服务商")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .glassSurface(18)
            }
            .buttonStyle(.plain)
        }
    }

    private func sectionTitle(_ title: String, note: String? = nil) -> some View {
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
        .padding(.top, 6)
    }

    private func isCurrent(_ target: ModelTarget) -> Bool {
        settings.resolvedDefaultTarget() == target
    }
}
