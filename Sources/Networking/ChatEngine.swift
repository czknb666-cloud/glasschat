import Foundation

// MARK: - 统一推理接口
//
// 远端 OpenAI 协议、Apple 端侧模型、本地 GGUF 三类后端都实现这一个协议，
// 对话层完全不关心 token 从哪来。

protocol ChatEngine: AnyObject {
    /// 展示在气泡上的模型标识
    var label: String { get }
    var isLocal: Bool { get }
    /// 该引擎对应的后端标识，用于把会话绑定到具体服务商 / 本地模型
    var target: ModelTarget { get }
    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error>
}

enum EngineError: LocalizedError {
    case noTarget
    case missingKey(String)
    case badURL(String)
    case unavailable(String)
    case server(Int, String)
    case transport(String)
    case notImplemented(String)

    var errorDescription: String? {
        switch self {
        case .noTarget:
            return "还没有可用的模型，请先在「模型」页选择服务商或下载本地模型。"
        case .missingKey(let name):
            return "「\(name)」还没有填写 API Key。"
        case .badURL(let raw):
            return "服务地址格式不正确：\(raw)"
        case .unavailable(let reason):
            return reason
        case .server(let code, let body):
            return "服务端返回 \(code)\(body.isEmpty ? "" : "：\(body)")"
        case .transport(let msg):
            return msg
        case .notImplemented(let what):
            return "\(what) 尚未在当前构建中启用。"
        }
    }
}

@MainActor
enum EngineFactory {
    static func make(target: ModelTarget?, settings: SettingsStore) -> ChatEngine? {
        guard let target else { return nil }
        switch target {
        case .remote(let id):
            guard let profile = settings.provider(id: id) else { return nil }
            return RemoteEngine(profile: profile)
        case .appleOnDevice:
            #if canImport(FoundationModels) && APPLE_FM
            if #available(iOS 26.0, *) {
                return AppleOnDeviceEngine()
            }
            #endif
            return nil
        case .localFile(let modelID):
            #if LOCAL_LLAMA
            if let model = LocalModelCatalog.model(id: modelID) {
                return LlamaEngine(model: model)
            }
            #endif
            _ = modelID
            return nil
        }
    }
}

// MARK: - 远端 OpenAI 兼容后端

final class RemoteEngine: ChatEngine {
    let profile: ProviderProfile
    private let client: OpenAIClient

    init(profile: ProviderProfile) {
        self.profile = profile
        self.client = OpenAIClient(profile: profile)
    }

    var label: String { "\(profile.name) · \(profile.model)" }
    var isLocal: Bool { profile.isLAN }
    var target: ModelTarget { .remote(providerID: profile.id) }

    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        client.stream(system: system, messages: messages)
    }
}
