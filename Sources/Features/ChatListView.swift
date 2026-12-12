import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var store: ChatStore
    @EnvironmentObject private var settings: SettingsStore
    @State private var path = [UUID]()
    @State private var renameTarget: Conversation?
    @State private var renameText = ""

    private let suggestions = [
        ("square.and.pencil", "帮我写一份周报"),
        ("text.book.closed", "用一句话解释量子纠缠"),
        ("character.book.closed", "把这段话翻译成英文"),
        ("lightbulb", "给我三个周末出游的点子")
    ]

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AuroraBackground()

                ScrollView {
                    VStack(spacing: 14) {
                        header
                        if store.sortedConversations.isEmpty {
                            emptyState
                        } else {
                            ForEach(store.sortedConversations) { convo in
                                NavigationLink(value: convo.id) {
                                    ConversationRow(convo: convo)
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
                        Spacer(minLength: 90)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            startNew()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.system(size: 17, weight: .bold))
                                Text("新对话")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.glass(Palette.accent, radius: 26))
                        .padding(.trailing, 20)
                        .padding(.bottom, 14)
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("对话")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.resolvedDefaultTarget() == nil ? Palette.amber : Palette.mint)
                        .frame(width: 7, height: 7)
                    Text(settings.displayName(for: settings.resolvedDefaultTarget()))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .glassSurface(14)
            }

            if !store.sortedConversations.isEmpty {
                Text("\(store.sortedConversations.count) 个对话 · 全程本地存储")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                Text("开始第一次对话")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                Text("先挑一句试试，或者直接点右下角新建。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(26)

            ForEach(suggestions, id: \.1) { item in
                Button {
                    quickAsk(item.1)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.0)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 30, height: 30)
                            .background(Palette.accent.opacity(0.14), in: Circle())
                        Text(item.1)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface(20)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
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

// MARK: - 行

struct ConversationRow: View {
    let convo: Conversation

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Palette.accent.opacity(0.85), Palette.violet.opacity(0.85)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(convo.title)
                        .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(Format.relative(convo.updatedAt))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Text(convo.preview)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if let target = convo.target {
                        CapsuleTag(text: target.kindLabel, color: Palette.mint, icon: "cpu")
                    }
                    Text("\(convo.summaryCount) 轮")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(22)
    }
}
