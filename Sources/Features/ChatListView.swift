import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var store: ChatStore
    @EnvironmentObject private var settings: SettingsStore
    @State private var path = [UUID]()
    @State private var renameTarget: Conversation?
    @State private var renameText = ""
    @State private var query = ""
    @StateObject private var updater = UpdateChecker.shared
    @Environment(\.openURL) private var openURL
    @State private var showUpdateSheet = false

    private let suggestions = [
        ("square.and.pencil", "帮我写一份周报"),
        ("text.book.closed", "用一句话解释量子纠缠"),
        ("character.book.closed", "把这段话翻译成英文"),
        ("lightbulb", "给我三个周末出游的点子")
    ]

    // MARK: 分组

    private struct DayGroup: Identifiable {
        let id: String
        let title: String
        let items: [Conversation]
    }

    private var filtered: [Conversation] {
        let all = store.sortedConversations
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.preview.localizedCaseInsensitiveContains(q)
        }
    }

    private var groups: [DayGroup] {
        let cal = Calendar.current
        var today: [Conversation] = []
        var yesterday: [Conversation] = []
        var week: [Conversation] = []
        var older: [Conversation] = []
        for c in filtered {
            if cal.isDateInToday(c.updatedAt) { today.append(c) }
            else if cal.isDateInYesterday(c.updatedAt) { yesterday.append(c) }
            else if let days = cal.dateComponents([.day], from: c.updatedAt, to: Date()).day, days < 7 { week.append(c) }
            else { older.append(c) }
        }
        return [
            DayGroup(id: "today", title: "今天", items: today),
            DayGroup(id: "yesterday", title: "昨天", items: yesterday),
            DayGroup(id: "week", title: "最近七天", items: week),
            DayGroup(id: "older", title: "更早", items: older)
        ].filter { !$0.items.isEmpty }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        updateBanner
                        searchField

                        if filtered.isEmpty {
                            emptyState
                        } else {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        Text(group.title)
                                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.secondary)
                                        Text("\(group.items.count)")
                                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.leading, 4)

                                    VStack(spacing: 8) {
                                        ForEach(group.items) { convo in
                                            NavigationLink(value: convo.id) {
                                                SessionRow(convo: convo,
                                                           isStreaming: store.isStreaming && convo.messages.last?.id == store.liveMessageID)
                                            }
                                            .buttonStyle(.plain)
                                            .contextMenu {
                                                Button {
                                                    renameTarget = convo
                                                    renameText = convo.title
                                                } label: {
                                                    Label("重命名", systemImage: "pencil")
                                                }
                                                Button(role: .destructive) {
                                                    store.delete(convo.id)
                                                } label: {
                                                    Label("删除", systemImage: "trash")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Spacer(minLength: 96)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            startNew()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 56, height: 56)
                                .background(
                                    LinearGradient(colors: [Palette.accent, Palette.accent],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: Circle()
                                )
                                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                                .shadow(color: Palette.accent.opacity(0.45), radius: 16, x: 0, y: 8)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 20)
                        .padding(.bottom, 12)
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await updater.checkSilently()
                if updater.hasUpdate { showUpdateSheet = true }
            }
            .sheet(isPresented: $showUpdateSheet) {
                if let info = updater.latest {
                    UpdateSheet(info: info,
                                currentVersion: UpdateChecker.currentVersion,
                                currentBuild: UpdateChecker.currentBuild,
                                onLater: { updater.dismiss() })
                }
            }
            .navigationDestination(for: UUID.self) { id in
                ChatView(conversationID: id)
            }
            .alert("重命名", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("对话名称", text: $renameText)
                Button("取消", role: .cancel) { renameTarget = nil }
                Button("保存") {
                    if let target = renameTarget { store.rename(target.id, to: renameText) }
                    renameTarget = nil
                }
            }
        }
    }

    // MARK: 顶部

    @ViewBuilder
    private var updateBanner: some View {
        if let latest = updater.latest, updater.hasUpdate {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Palette.accent.opacity(0.16))
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text("有新版 \(latest.version)（build \(latest.build)）")
                        .font(.system(size: 14.5, weight: .semibold))
                    Text(latest.notes?.first ?? "点击去服务器下载")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)

                Button {
                    showUpdateSheet = true
                } label: {
                    Text("下载")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Palette.accent, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeOut(duration: 0.2)) { updater.dismiss() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Palette.accent.opacity(0.25), lineWidth: 1)
            )
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("对话")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Spacer()
                Menu {
                    ForEach(settings.providers) { p in
                        Button("\(p.name) · \(p.model)") {
                            settings.settings.defaultTarget = .remote(providerID: p.id)
                            settings.flush()
                        }
                    }
                    if LocalBackends.appleOnDevice.available {
                        Button("Apple 端侧模型") {
                            settings.settings.defaultTarget = .appleOnDevice
                            settings.flush()
                        }
                    }
                    ForEach(LocalModelCatalog.all.filter { ModelLibrary.shared.isInstalled($0) }) { m in
                        Button("\(m.shortName) · 本地") {
                            settings.settings.defaultTarget = .localFile(modelID: m.id)
                            settings.flush()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(settings.resolvedDefaultTarget() == nil ? Palette.amber : Palette.mint)
                            .frame(width: 7, height: 7)
                        Text(settings.displayName(for: settings.resolvedDefaultTarget()))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassSurface(14)
                }
            }
        }
    }

    private var searchField: some View {        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.tertiary)
            TextField("搜索对话", text: $query)
                .font(.system(size: 14))
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .glassSurface(18)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !query.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("没有匹配的对话")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text("换个关键词试试")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(20)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ZStack {
                        Circle().fill(Palette.accent.opacity(0.18))
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    .frame(width: 46, height: 46)
                    Text("开始第一次对话")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text("挑一句试试，或者点右下角新建。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(22)

                ForEach(suggestions, id: \.1) { item in
                    Button {
                        quickAsk(item.1)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(Palette.accent.opacity(0.16))
                                Image(systemName: item.0)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Palette.accent)
                            }
                            .frame(width: 36, height: 36)
                            Text(item.1)
                                .font(.system(size: 14))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassSurface(18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 动作

    private func startNew() {
        let target = settings.resolvedDefaultTarget()
        let id = store.newConversation(target: target)
        Haptics.tap()
        path.append(id)
    }

    private func quickAsk(_ text: String) {
        let target = settings.resolvedDefaultTarget()
        let id = store.newConversation(target: target)
        if let engine = EngineFactory.make(target: target, settings: settings) {
            store.send(text: text, in: id, engine: engine, system: settings.systemPrompt(for: target))
        } else {
            store.show(EngineError.noTarget.localizedDescription)
        }
        path.append(id)
    }
}

// MARK: - 会话行（44pt 圆底 + 标题 + 摘要）

struct SessionRow: View {
    let convo: Conversation
    var isStreaming: Bool = false

    private var tint: Color { Palette.tint(hashOf: convo.title) }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(tint.opacity(0.18))
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(convo.title)
                        .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if isStreaming {
                        PulseDot(color: Palette.mint)
                    }
                }
                Text(convo.preview)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Text(Format.relative(convo.updatedAt))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                if let target = convo.target {
                    Text(target.kindLabel)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(20)
    }
}
