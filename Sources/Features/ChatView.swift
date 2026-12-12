import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ChatView: View {
    let conversationID: UUID

    @EnvironmentObject private var store: ChatStore
    @EnvironmentObject private var settings: SettingsStore

    @State private var draft = ""
    @State private var showClearConfirm = false
    @State private var showLibrary = false

    private var convo: Conversation? { store.conversation(conversationID) }
    private var messages: [ChatMessage] { convo?.messages ?? [] }
    private var target: ModelTarget? { convo?.target ?? settings.resolvedDefaultTarget() }
    private var onDeviceStatus: (available: Bool, text: String) { LocalBackends.appleOnDevice }
    private var installedLocalModels: [LocalModel] {
        LocalModelCatalog.all.filter { ModelLibrary.shared.isInstalled($0) }
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        if messages.isEmpty {
                            placeholder
                        } else {
                            ForEach(messages) { message in
                                MessageRow(
                                    message: message,
                                    isLive: store.isLive(message),
                                    liveText: store.liveText
                                )
                                .id(message.id)
                            }
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("bottom")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onAppear {
                    scroll(proxy, animated: false)
                }
                .onChange(of: store.liveText) { _, _ in
                    scroll(proxy, animated: false)
                }
                .onChange(of: messages.count) { _, _ in
                    scroll(proxy, animated: true)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            ComposerBar(
                text: $draft,
                isStreaming: store.isStreaming,
                placeholder: placeholderText,
                onSend: send,
                onStop: { store.stop() },
                onOpenLibrary: { showLibrary = true }
            )
        }
        .sheet(isPresented: $showLibrary) {
            PromptLibraryView { item in
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draft = item.text
                } else {
                    draft += "\n" + item.text
                }
            }
        }
        .navigationTitle(convo?.title ?? "对话")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                modelMenu
                Menu {
                    Button {
                        regenerate()
                    } label: {
                        Label("重新生成", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.isStreaming || messages.isEmpty)

                    Button {
                        copyAll()
                    } label: {
                        Label("复制全文", systemImage: "doc.on.doc")
                    }

                    ShareLink(item: exportText) {
                        Label("导出对话", systemImage: "square.and.arrow.up")
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("清空消息", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("清空这个对话的全部消息？", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                store.clearMessages(conversationID)
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: 子视图

    private var placeholderText: String {
        switch target {
        case .appleOnDevice?: return "问点端侧模型能回答的…"
        case .localFile?: return "本地模型已就绪，说点什么"
        case .remote?: return "输入消息，回车换行"
        case nil: return "先去「模型」页挑一个模型"
        }
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Palette.accent.opacity(0.9))
            Text("这是一个新对话")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Text(settings.subtitle(for: target))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var modelMenu: some View {
        Menu {
            Section("服务商") {
                ForEach(settings.providers) { p in
                    Button {
                        pick(.remote(providerID: p.id))
                    } label: {
                        Label("\(p.name) · \(p.model)", systemImage: p.apiKey.isEmpty && !p.isLAN ? "key.slash" : "cloud")
                    }
                }
                if settings.providers.isEmpty {
                    Text("还没有服务商")
                }
            }

            Section("端侧") {
                Button {
                    pick(.appleOnDevice)
                } label: {
                    Label("Apple 端侧模型 · \(onDeviceStatus.text)", systemImage: "cpu")
                }
                .disabled(!onDeviceStatus.available)
            }

            Section("本地文件") {
                if installedLocalModels.isEmpty {
                    Text("还没有下载模型")
                } else {
                    ForEach(installedLocalModels) { m in
                        Button {
                            pick(.localFile(modelID: m.id))
                        } label: {
                            Label("\(m.shortName) · \(m.params)", systemImage: "cpu")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                Text(settings.displayName(for: target))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }

    // MARK: 动作

    private func pick(_ newTarget: ModelTarget) {
        settings.settings.defaultTarget = newTarget
        store.setTarget(newTarget, for: conversationID)
        Haptics.tap()
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !store.isStreaming else { return }
        guard let engine = EngineFactory.make(target: target, settings: settings) else {
            store.show(missingHint())
            return
        }
        draft = ""
        store.send(text: text, in: conversationID, engine: engine, system: settings.systemPrompt(for: target))
    }

    private func regenerate() {
        guard let engine = EngineFactory.make(target: target, settings: settings) else {
            store.show(missingHint())
            return
        }
        store.regenerate(in: conversationID, engine: engine, system: settings.systemPrompt(for: target))
    }

    private func missingHint() -> String {
        switch target {
        case nil:
            return "还没有可用模型：去「模型」页选服务商，或下载一个本地模型。"
        case .remote(let id)?:
            if let p = settings.provider(id: id), p.apiKey.isEmpty, !p.isLAN {
                return "「\(p.name)」缺少 API Key，去设置里补上。"
            }
            return EngineError.noTarget.localizedDescription
        case .appleOnDevice?:
            return "端侧模型不可用：\(LocalBackends.appleOnDevice.text)"
        case .localFile?:
            return LocalBackends.llamaHint
        }
    }

    private var exportText: String {
        let title = convo?.title ?? "对话"
        let body = messages
            .filter { $0.role != .system }
            .map { ($0.role == .user ? "**我：**\n" : "") + $0.content }
            .joined(separator: "\n\n---\n\n")
        return "# \(title)\n\n\(body)\n"
    }

    private func copyAll() {
        let text = messages
            .filter { $0.role != .system }
            .map { ($0.role == .user ? "我：" : "AI：") + $0.content }
            .joined(separator: "\n\n")
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        store.show("已复制到剪贴板", isError: false)
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation(.easeOut(duration: 0.22)) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        } else {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }
}

// MARK: - 消息气泡

struct MessageRow: View {
    let message: ChatMessage
    let isLive: Bool
    let liveText: String

    @StateObject private var speech = SpeechService.shared

    private var isUser: Bool { message.role == .user }
    private var display: String {
        isLive ? liveText : message.content
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isUser { Spacer(minLength: 40) }

            if !isUser {
                avatar
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 5) {
                content

                HStack(spacing: 6) {
                    if isLive {
                        PulseDot(color: Palette.accent)
                        Text("生成中")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else if let label = message.modelLabel, !isUser {
                        Text(label)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    Text(timeText)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)

                    if !isUser && !isLive && !display.isEmpty {
                        Button {
                            speech.toggle(text: display, id: message.id)
                        } label: {
                            Image(systemName: speech.isSpeaking(message.id) ? "speaker.slash.fill" : "speaker.wave.2")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }

            if !isUser { Spacer(minLength: 40) }
        }
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(isUser
                      ? LinearGradient(colors: [Palette.accent, Palette.accent],
                                       startPoint: .top, endPoint: .bottom)
                      : LinearGradient(colors: [Palette.mint.opacity(0.20), Palette.mint.opacity(0.20)],
                                       startPoint: .top, endPoint: .bottom))
                .frame(width: 30, height: 30)
            Image(systemName: isUser ? "person.fill" : "quote.bubble.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isUser ? .white : Palette.mint)
        }
    }

    @ViewBuilder
    private var content: some View {
        if display.isEmpty && isLive {
            TimelineView(.periodic(from: .now, by: 0.35)) { ctx in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(Palette.accent.opacity(0.75))
                            .frame(width: 6, height: 6)
                            .opacity(0.3 + 0.7 * (Double((Int(ctx.date.timeIntervalSince1970 * 3) + i) % 3) / 2.0))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .glassSurface(20)
            }
        } else {
            MarkdownText(text: display + (isLive ? "▍" : ""),
                         tint: message.isError ? Palette.rose : .primary)
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .glassSurface(20, tint: isUser ? Palette.accent : .clear)
                .contextMenu {
                    Button {
                        copyBody()
                    } label: {
                        Label("复制这条", systemImage: "doc.on.doc")
                    }
                }
        }
    }

    private func copyBody() {
        #if canImport(UIKit)
        UIPasteboard.general.string = display
        #endif
        Haptics.tap()
    }

    private var timeText: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: message.createdAt)
    }
}
