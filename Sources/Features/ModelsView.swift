import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var library = ModelLibrary.shared
    @State private var showProviderSheet = false
    @State private var showDeleteConfirm: LocalModel?
    @State private var showLogsFor: LocalModel?

    private var onDevice: (available: Bool, text: String) { LocalBackends.appleOnDevice }

    private var downloading: [LocalModel] {
        LocalModelCatalog.all.filter { library.isActive($0) }
    }

    private var others: [LocalModel] {
        LocalModelCatalog.all.filter { !library.isActive($0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 22) {
                        header
                        sourceBar
                        onDeviceCard

                        if !downloading.isEmpty {
                            section("下载中") {
                                ForEach(downloading) { model in
                                    ModelRow(model: model,
                                             library: library,
                                             isCurrent: isCurrent(.localFile(modelID: model.id)),
                                             onUse: { use(model) },
                                             onDelete: { showDeleteConfirm = model },
                                             onLogs: { showLogsFor = model })
                                }
                            }
                        }

                        section("本地模型") {
                            ForEach(others) { model in
                                ModelRow(model: model,
                                         library: library,
                                         isCurrent: isCurrent(.localFile(modelID: model.id)),
                                         onUse: { use(model) },
                                         onDelete: { showDeleteConfirm = model },
                                         onLogs: { showLogsFor = model })
                            }
                            if library.diskUsage > 0 {
                                HStack {
                                    Text("已占用 \(Format.bytes(library.diskUsage))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("推理需开启 LOCAL_LLAMA 重新打包")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 4)
                                .padding(.top, 2)
                            }
                        }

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
            .sheet(isPresented: $showProviderSheet) {
                ProviderEditorView(profile: nil) { saved in
                    settings.upsert(saved)
                    settings.settings.defaultTarget = .remote(providerID: saved.id)
                }
            }
            .sheet(item: $showLogsFor) { model in
                DownloadLogSheet(model: model, lines: library.logs[model.id] ?? [])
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

    // MARK: 头

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("模型")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text("端侧 / 本地 / 云端，随时切换")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                library.refreshInstalled()
                Haptics.tap()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .glassSurface(17)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 下载源

    private var sourceBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(DownloadPreference.allCases) { pref in
                    let selected = library.preference == pref
                    Button {
                        library.preference = pref
                        Haptics.tap()
                    } label: {
                        Text(pref.label)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? .white : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background {
                                Capsule().fill(selected
                                               ? AnyShapeStyle(LinearGradient(colors: [Palette.accent, Palette.accent],
                                                                              startPoint: .leading, endPoint: .trailing))
                                               : AnyShapeStyle(Color.clear))
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .glassSurface(20)

            HStack(spacing: 10) {
                ForEach(DownloadHost.allCases) { host in
                    HStack(spacing: 5) {
                        Image(systemName: host.symbol)
                            .font(.system(size: 10, weight: .semibold))
                        Text(host.label)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                        probeBadge(for: host)
                    }
                    .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                Button("测速") {
                    library.probeAll()
                    Haptics.tap()
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.accent)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func probeBadge(for host: DownloadHost) -> some View {
        if let probe = library.probes[host] {
            switch probe.state {
            case .probing:
                Text("…").foregroundStyle(.tertiary)
            case .ok:
                Text(probe.detail).foregroundStyle(Palette.mint)
            case .failed:
                Text(probe.detail).foregroundStyle(Palette.rose).lineLimit(1)
            case .idle:
                EmptyView()
            }
        }
    }

    // MARK: 端侧

    private var onDeviceCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Palette.violet.opacity(0.18))
                Image(systemName: "apple.logo")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.violet)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text("Apple 端侧模型")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text(onDevice.available ? "离线 · 免费 · 不出设备" : onDevice.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)

            if onDevice.available {
                if isCurrent(.appleOnDevice) {
                    CapsuleTag(text: "当前", color: Palette.mint, icon: "checkmark")
                } else {
                    Button {
                        settings.settings.defaultTarget = .appleOnDevice
                        settings.flush()
                        Haptics.success()
                    } label: {
                        Text("使用").font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Palette.violet, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                CapsuleTag(text: "不可用", color: Palette.amber)
            }
        }
        .padding(14)
        .glassSurface(22)
    }

    // MARK: 通用小节

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 8) { content() }
        }
    }

    // MARK: 服务商

    private var providerSection: some View {
        section("云端服务商") {
            ForEach(settings.providers) { p in
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Palette.accent.opacity(0.18))
                        Image(systemName: p.isLAN ? "wifi.router.fill" : "cloud.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.accent)
                    }
                    .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Text(p.model)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)

                    if isCurrent(.remote(providerID: p.id)) {
                        CapsuleTag(text: "当前", color: Palette.mint, icon: "checkmark")
                    } else if p.apiKey.isEmpty && !p.isLAN {
                        CapsuleTag(text: "缺 Key", color: Palette.amber, icon: "key")
                    } else {
                        Button {
                            settings.settings.defaultTarget = .remote(providerID: p.id)
                            settings.flush()
                            Haptics.tap()
                        } label: {
                            Text("使用")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.accent)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Palette.accent.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(13)
                .glassSurface(20)
            }

            Button {
                showProviderSheet = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "plus.circle.fill")
                    Text("添加服务商")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .glassSurface(18)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 动作

    private func use(_ model: LocalModel) {
        settings.settings.defaultTarget = .localFile(modelID: model.id)
        settings.flush()
        Haptics.success()
    }

    private func isCurrent(_ target: ModelTarget) -> Bool {
        settings.resolvedDefaultTarget() == target
    }
}

// MARK: - 模型行

struct ModelRow: View {
    let model: LocalModel
    @ObservedObject var library: ModelLibrary
    let isCurrent: Bool
    let onUse: () -> Void
    let onDelete: () -> Void
    let onLogs: () -> Void

    private var installed: Bool { library.isInstalled(model) }
    private var active: Bool { library.isActive(model) }
    private var progress: Double { library.progress[model.id] ?? 0 }
    private var tint: Color { Palette.tint(model.tintKey) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                glyph

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(model.shortName)
                            .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        if !installed && !active {
                            Text(model.params)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(tint)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(tint.opacity(0.16), in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
                trailing
            }

            if active {
                progressBlock
            }

            if let failure = library.failures[model.id], !active {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.rose)
                    Text(failure)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(13)
        .glassSurface(22, tint: active ? tint : (installed ? Palette.mint : .clear))
        .contextMenu {
            if installed {
                Button { onUse() } label: { Label("设为默认", systemImage: "checkmark.circle") }
                if !model.isBundled {
                    Button(role: .destructive) { onDelete() } label: { Label("删除模型", systemImage: "trash") }
                }
            }
            if (library.logs[model.id]?.isEmpty == false) || library.failures[model.id] != nil {
                Button { onLogs() } label: { Label("下载日志", systemImage: "doc.text.magnifyingglass") }
            }
        }
    }

    // MARK: 图标 / 进度环

    private var glyph: some View {
        ZStack {
            Circle().fill(tint.opacity(0.18))
            Image(systemName: installed ? "checkmark.seal.fill" : "cpu.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)

            if active {
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(
                        AngularGradient(colors: [tint, tint, tint],
                                        center: .center,
                                        startAngle: .degrees(0),
                                        endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .padding(1)
            }
        }
        .frame(width: 44, height: 44)
    }

    private var subtitle: String {
        if active {
            return "\(Format.bytes(library.received[model.id] ?? 0)) / \(Format.bytes(library.total[model.id] ?? model.approxBytes))"
        }
        if installed {
            if model.isBundled {
                return "随 App 打包 · \(Format.bytes(library.sizeOnDisk(of: model))) · 无需下载"
            }
            return "\(Format.bytes(library.sizeOnDisk(of: model))) · 已下载"
        }
        return "\(model.author) · \(model.quantization) · \(model.sizeText)"
    }

    // MARK: 右侧控件

    @ViewBuilder
    private var trailing: some View {
        if active {
            Button {
                library.cancel(model)
                Haptics.tap()
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.rose)
                    .frame(width: 32, height: 32)
                    .background(Palette.rose.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
        } else if installed {
            if isCurrent {
                CapsuleTag(text: "当前", color: Palette.mint, icon: "checkmark")
            } else {
                Button(action: onUse) {
                    Text("使用")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Palette.accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        } else {
            Button {
                library.download(model)
                Haptics.tap()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 10, weight: .bold))
                    Text("下载")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13).padding(.vertical, 7)
                .background(LinearGradient(colors: [tint, tint],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 进度

    private var progressBlock: some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.16))
                    Capsule()
                        .fill(LinearGradient(colors: [tint, tint],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * progress))
                }
            }
            .frame(height: 6)

            HStack(spacing: 6) {
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
                if let host = library.currentHost[model.id] {
                    Text(host.label)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                Text(Format.speed(library.speed[model.id] ?? 0))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                if !library.etaText(for: model).isEmpty {
                    Text("·").foregroundStyle(.tertiary)
                    Text(library.etaText(for: model))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - 下载日志

struct DownloadLogSheet: View {
    let model: LocalModel
    let lines: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.displayName)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                        if lines.isEmpty {
                            Text("没有记录").font(.caption).foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassSurface(20)
                    .padding(16)
                }
            }
            .navigationTitle("下载日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
