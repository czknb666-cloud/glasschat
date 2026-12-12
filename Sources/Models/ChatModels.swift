import Foundation

// MARK: - 消息 / 会话

enum ChatRole: String, Codable, Hashable {
    case system
    case user
    case assistant
}

struct ChatMessage: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var role: ChatRole
    var content: String
    var createdAt: Date = Date()
    var isError: Bool = false
    /// 本条回复实际使用的模型名，用于在气泡上标注。
    var modelLabel: String?

    static func user(_ text: String) -> ChatMessage {
        ChatMessage(role: .user, content: text)
    }

    static func assistant(_ text: String = "", model: String? = nil) -> ChatMessage {
        ChatMessage(role: .assistant, content: text, modelLabel: model)
    }
}

/// 一次对话使用哪个后端。
enum ModelTarget: Codable, Hashable {
    case remote(providerID: UUID)
    case appleOnDevice
    case localFile(modelID: String)

    var kindLabel: String {
        switch self {
        case .remote: return "服务商"
        case .appleOnDevice: return "端侧"
        case .localFile: return "本地文件"
        }
    }
}

struct Conversation: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String = "新对话"
    var messages: [ChatMessage] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var target: ModelTarget?

    var preview: String {
        guard let last = messages.last(where: { $0.role != .system }) else { return "还没有消息" }
        let text = last.content.replacingOccurrences(of: "\n", with: " ")
        return text.isEmpty ? "（空）" : text
    }

    var summaryCount: Int {
        messages.filter { $0.role == .user }.count
    }
}

// MARK: - 服务商

struct ProviderProfile: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// 兼容 OpenAI 协议的服务地址，例如 https://api.deepseek.com/v1
    var baseURL: String
    var apiKey: String = ""
    var model: String
    var temperature: Double = 0.7
    var maxTokens: Int = 2048
    var systemPrompt: String = "你是一个中文助手，回答简洁、准确。"
    var isLAN: Bool = false

    var needsKey: Bool { !isLAN }

    static let presets: [ProviderProfile] = [
        ProviderProfile(
            name: "OpenAI",
            baseURL: "https://api.openai.com/v1",
            model: "gpt-4o-mini"
        ),
        ProviderProfile(
            name: "DeepSeek",
            baseURL: "https://api.deepseek.com/v1",
            model: "deepseek-chat"
        ),
        ProviderProfile(
            name: "Moonshot 月之暗面",
            baseURL: "https://api.moonshot.cn/v1",
            model: "moonshot-v1-8k"
        ),
        ProviderProfile(
            name: "智谱 GLM",
            baseURL: "https://open.bigmodel.cn/api/paas/v4",
            model: "glm-4-flash"
        ),
        ProviderProfile(
            name: "硅基流动",
            baseURL: "https://api.siliconflow.cn/v1",
            model: "Qwen/Qwen2.5-7B-Instruct"
        ),
        ProviderProfile(
            name: "Ollama（局域网）",
            baseURL: "http://192.168.1.10:11434/v1",
            model: "qwen2.5:7b",
            isLAN: true
        ),
        ProviderProfile(
            name: "LM Studio（局域网）",
            baseURL: "http://192.168.1.10:1234/v1",
            model: "local-model",
            isLAN: true
        )
    ]
}

// MARK: - 设置

enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

struct AppSettings: Codable {
    var providers: [ProviderProfile] = ProviderProfile.presets
    var defaultTarget: ModelTarget? = nil
    var appearance: AppAppearance = .system
    var haptics: Bool = true
    var historyLimit: Int = 24
}
