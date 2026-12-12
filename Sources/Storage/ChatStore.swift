import Foundation
import Combine

/// 对话状态的唯一持有者：消息追加、流式增量、落盘、错误提示。
@MainActor
final class ChatStore: ObservableObject {
    @Published private(set) var conversations: [Conversation] = []
    /// 正在流式输出的文本（单独持有，避免每个 token 都改 messages 数组）
    @Published private(set) var liveText: String = ""
    @Published private(set) var liveMessageID: UUID?
    @Published private(set) var isStreaming: Bool = false
    @Published var banner: Banner?

    struct Banner: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var isError: Bool = true
    }

    private var streamTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var dismissing: Task<Void, Never>?
    /// 每次开始 / 停止流式都自增，避免取消后的回调覆盖已有结果
    private var generation: Int = 0

    init() {
        if let loaded = JSONStore.load([Conversation].self, from: AppPaths.conversationsFile) {
            conversations = loaded.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    // MARK: 查询

    var sortedConversations: [Conversation] {
        conversations.sorted { $0.updatedAt > $1.updatedAt }
    }

    func conversation(_ id: UUID) -> Conversation? {
        conversations.first { $0.id == id }
    }

    func index(of id: UUID) -> Int? {
        conversations.firstIndex { $0.id == id }
    }

    /// 是否是当前正在输出的那条消息
    func isLive(_ message: ChatMessage) -> Bool {
        isStreaming && message.id == liveMessageID
    }

    // MARK: 会话管理

    @discardableResult
    func newConversation(target: ModelTarget?) -> UUID {
        let convo = Conversation(target: target)
        conversations.insert(convo, at: 0)
        scheduleSave()
        return convo.id
    }

    func delete(_ id: UUID) {
        if isStreaming, let live = liveMessageID,
           conversation(id)?.messages.contains(where: { $0.id == live }) == true {
            stop()
        }
        conversations.removeAll { $0.id == id }
        scheduleSave()
    }

    func deleteAll() {
        stop()
        conversations.removeAll()
        scheduleSave()
    }

    func rename(_ id: UUID, to title: String) {
        guard let idx = index(of: id) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        conversations[idx].title = trimmed.isEmpty ? "新对话" : trimmed
        scheduleSave()
    }

    func setTarget(_ target: ModelTarget, for id: UUID) {
        guard let idx = index(of: id) else { return }
        conversations[idx].target = target
        scheduleSave()
    }

    func clearMessages(_ id: UUID) {
        guard let idx = index(of: id) else { return }
        stop()
        conversations[idx].messages.removeAll()
        conversations[idx].updatedAt = Date()
        scheduleSave()
    }

    /// 和服务端全量合并：同 id 取 updatedAt 较新的那份。
    func mergeFromServer(_ remote: [Conversation]) {
        var map: [UUID: Conversation] = [:]
        for c in conversations { map[c.id] = c }
        for r in remote {
            if let local = map[r.id] {
                if r.updatedAt > local.updatedAt { map[r.id] = r }
            } else {
                map[r.id] = r
            }
        }
        conversations = map.values.sorted { $0.updatedAt > $1.updatedAt }
        scheduleSave()
    }

    // MARK: 发送

    func send(text: String, in conversationID: UUID, engine: ChatEngine, system: String) {
        guard !isStreaming else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let idx = index(of: conversationID) else { return }

        conversations[idx].messages.append(.user(trimmed))
        if conversations[idx].title.isEmpty || conversations[idx].title == "新对话" {
            conversations[idx].title = Self.makeTitle(trimmed)
        }
        conversations[idx].target = engine.target
        conversations[idx].updatedAt = Date()
        startStreaming(at: idx, engine: engine, system: system)
    }

    /// 重答：删掉最后一条助手消息，用同样的上下文再来一次。
    func regenerate(in conversationID: UUID, engine: ChatEngine, system: String) {
        guard !isStreaming, let idx = index(of: conversationID) else { return }
        if conversations[idx].messages.last?.role == .assistant {
            conversations[idx].messages.removeLast()
        }
        guard conversations[idx].messages.contains(where: { $0.role == .user }) else { return }
        startStreaming(at: idx, engine: engine, system: system)
    }

    private func startStreaming(at idx: Int, engine: ChatEngine, system: String) {
        let history = conversations[idx].messages.filter { $0.role != .system }
        let convoID = conversations[idx].id
        let assistant = ChatMessage(role: .assistant, content: "", modelLabel: engine.label)
        let assistantID = assistant.id

        conversations[idx].messages.append(assistant)
        liveMessageID = assistantID
        liveText = ""
        isStreaming = true

        generation &+= 1
        let gen = generation

        streamTask = Task { [weak self] in
            guard let self else { return }
            var failure: String?
            var buffer = ""
            var lastFlush = Date()

            do {
                for try await delta in engine.stream(system: system, messages: history) {
                    if Task.isCancelled { break }
                    buffer += delta
                    if Date().timeIntervalSince(lastFlush) > 0.033 {
                        self.liveText += buffer
                        buffer.removeAll(keepingCapacity: true)
                        lastFlush = Date()
                    }
                }
                if !buffer.isEmpty { self.liveText += buffer }
            } catch is CancellationError {
                if !buffer.isEmpty { self.liveText += buffer }
            } catch {
                if !buffer.isEmpty { self.liveText += buffer }
                failure = error.localizedDescription
            }

            self.finishStreaming(conversationID: convoID,
                                 assistantID: assistantID,
                                 engineLabel: engine.label,
                                 failure: failure,
                                 generation: gen)
        }
    }

    func stop() {
        generation &+= 1
        streamTask?.cancel()
        streamTask = nil
        if let live = liveMessageID, let idx = conversations.firstIndex(where: { convo in
            convo.messages.contains { $0.id == live }
        }) {
            commitLive(at: idx)
        }
        isStreaming = false
        scheduleSave()
    }

    private func finishStreaming(conversationID: UUID, assistantID: UUID, engineLabel: String, failure: String?, generation gen: Int) {
        guard gen == generation else { return }
        guard let idx = index(of: conversationID) else {
            liveText = ""
            liveMessageID = nil
            isStreaming = false
            streamTask = nil
            return
        }

        let text = liveText
        if let mIdx = conversations[idx].messages.firstIndex(where: { $0.id == assistantID }) {
            if text.isEmpty {
                conversations[idx].messages[mIdx].content = failure ?? "（没有返回内容）"
                conversations[idx].messages[mIdx].isError = true
            } else {
                conversations[idx].messages[mIdx].content = text
            }
            conversations[idx].messages[mIdx].modelLabel = engineLabel
        }
        conversations[idx].updatedAt = Date()

        liveText = ""
        liveMessageID = nil
        isStreaming = false
        streamTask = nil

        if let failure {
            show(failure)
        }
        scheduleSave()
    }

    private func commitLive(at idx: Int) {
        guard idx < conversations.count else { return }
        let text = liveText
        if let live = liveMessageID,
           let mIdx = conversations[idx].messages.firstIndex(where: { $0.id == live }) {
            if text.isEmpty {
                conversations[idx].messages.remove(at: mIdx)
            } else {
                conversations[idx].messages[mIdx].content = text
            }
        }
        conversations[idx].updatedAt = Date()
        liveText = ""
        liveMessageID = nil
    }

    // MARK: 提示

    func show(_ text: String, isError: Bool = true) {
        banner = Banner(text: text, isError: isError)
        dismissing?.cancel()
        dismissing = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if Task.isCancelled { return }
            self?.banner = nil
        }
    }

    // MARK: 落盘

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = conversations
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { return }
            JSONStore.save(snapshot, to: AppPaths.conversationsFile)
        }
    }

    func flush() {
        JSONStore.save(conversations, to: AppPaths.conversationsFile)
    }

    // MARK: 杂项

    static func makeTitle(_ text: String) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if flat.count <= 18 { return flat }
        return String(flat.prefix(18)) + "…"
    }
}
