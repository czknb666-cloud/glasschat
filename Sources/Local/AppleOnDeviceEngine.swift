import Foundation

// MARK: - Apple 端侧模型（iOS 26 / Apple Intelligence）
//
// 零下载、离线可用、不联网、不花钱。要求：
//   · 设备支持 Apple Intelligence（A17 Pro / M 系列及更新）
//   · 系统已开启 Apple Intelligence，且系统语言在支持列表内
// 编译需要 Xcode 26 SDK；没有该 SDK 时整个文件被裁掉，App 其余功能不受影响。

#if canImport(FoundationModels) && APPLE_FM
import FoundationModels

@available(iOS 26.0, *)
enum OnDeviceStatus: Equatable {
    case available
    case unavailable(String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var text: String {
        switch self {
        case .available: return "可用"
        case .unavailable(let reason): return reason
        }
    }
}

@available(iOS 26.0, *)
final class AppleOnDeviceEngine: ChatEngine {
    var label: String { "Apple 端侧模型" }
    var isLocal: Bool { true }
    var target: ModelTarget { .appleOnDevice }

    /// 查询系统内置模型可用性
    static var status: OnDeviceStatus {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            return .unavailable(describe(reason))
        @unknown default:
            return .unavailable("状态未知")
        }
    }

    private static func describe(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "此设备不支持 Apple Intelligence"
        case .appleIntelligenceNotEnabled:
            return "系统设置里尚未开启 Apple Intelligence"
        case .modelNotReady:
            return "端侧模型还在下载 / 准备中"
        @unknown default:
            return "端侧模型当前不可用"
        }
    }

    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    switch Self.status {
                    case .available:
                        break
                    case .unavailable(let reason):
                        throw EngineError.unavailable("端侧模型不可用：\(reason)")
                    }

                    // 端侧模型对超长上下文敏感，只带最近若干轮
                    let recent = Array(messages.suffix(12))
                    let prompt = Self.composePrompt(system: system, messages: recent)

                    let session = LanguageModelSession()
                    var emitted = false
                    let stream = session.streamResponse(to: prompt)
                    for try await snapshot in stream {
                        if Task.isCancelled { break }
                        let text = snapshot.content
                        if !text.isEmpty {
                            emitted = true
                            continuation.yield(text)
                        }
                    }
                    if !emitted {
                        continuation.yield("")
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// 端侧接口只吃一段文本，这里把 system + 历史压成单轮提示。
    private static func composePrompt(system: String, messages: [ChatMessage]) -> String {
        var lines: [String] = []
        let sys = system.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty {
            lines.append("【角色设定】\(sys)")
        }
        for m in messages.dropLast() {
            switch m.role {
            case .user: lines.append("用户：\(m.content)")
            case .assistant: lines.append("助手：\(m.content)")
            case .system: continue
            }
        }
        if let last = messages.last, last.role == .user {
            lines.append("用户：\(last.content)")
        }
        lines.append("助手：")
        return lines.joined(separator: "\n")
    }
}
#endif
