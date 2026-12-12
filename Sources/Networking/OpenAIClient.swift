import Foundation

/// 兼容 OpenAI Chat Completions 协议的客户端（SSE 流式）。
/// 覆盖 OpenAI / DeepSeek / Moonshot / 智谱 / 硅基流动 / Ollama / LM Studio / vLLM / one-api 等。
struct OpenAIClient {
    let profile: ProviderProfile
    private let session: URLSession

    init(profile: ProviderProfile, session: URLSession? = nil) {
        self.profile = profile
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = 120
            cfg.timeoutIntervalForResource = 600
            cfg.waitsForConnectivity = true
            self.session = URLSession(configuration: cfg)
        }
    }

    // MARK: URL 归一化

    var baseURLString: String {
        var raw = profile.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while raw.hasSuffix("/") { raw.removeLast() }
        // 已经带了版本段就不再追加
        let lower = raw.lowercased()
        if lower.hasSuffix("/v1") || lower.contains("/v1/") || lower.contains("/v1beta")
            || lower.contains("/openai") || lower.contains("/api/paas/v4") {
            return raw
        }
        return raw + "/v1"
    }

    private func endpoint(_ path: String) throws -> URL {
        let full = baseURLString + path
        guard let url = URL(string: full), url.scheme != nil, url.host != nil else {
            throw EngineError.badURL(profile.baseURL)
        }
        return url
    }

    // MARK: 请求构造

    private struct Payload: Encodable {
        struct Msg: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Msg]
        let stream: Bool
        let temperature: Double
        let max_tokens: Int?
    }

    private func makeRequest(stream: Bool, system: String, messages: [ChatMessage], override: Bool = false) throws -> URLRequest {
        let url = try endpoint("/chat/completions")

        var msgs: [Payload.Msg] = []
        let sys = system.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty {
            msgs.append(.init(role: "system", content: sys))
        }
        for m in messages where m.role != .system {
            msgs.append(.init(role: m.role.rawValue, content: m.content))
        }

        let payload = Payload(
            model: profile.model,
            messages: msgs,
            stream: stream,
            temperature: profile.temperature,
            max_tokens: profile.maxTokens > 0 ? profile.maxTokens : nil
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        req.setValue("GlassChat/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let key = profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONEncoder().encode(payload)
        return req
    }

    // MARK: 流式

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                let content: String?
                let reasoning_content: String?
                let role: String?
            }
            let delta: Delta?
            let message: Delta?
            let finish_reason: String?
        }
        struct APIError: Decodable { let message: String? }
        let choices: [Choice]?
        let error: APIError?
    }

    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let req = try makeRequest(stream: true, system: system, messages: messages)
                    let (bytes, response) = try await session.bytes(for: req)

                    guard let http = response as? HTTPURLResponse else {
                        throw EngineError.transport("没有拿到有效响应")
                    }
                    guard http.statusCode == 200 else {
                        var raw = ""
                        for try await line in bytes.lines {
                            raw += line + "\n"
                            if raw.count > 1500 { break }
                        }
                        throw EngineError.server(http.statusCode, Self.trimErrorMessage(raw))
                    }

                    var gotAny = false
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let raw = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        if raw.isEmpty { continue }
                        if raw == "[DONE]" { break }
                        guard let data = raw.data(using: .utf8) else { continue }
                        guard let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data) else { continue }
                        if let message = chunk.error?.message, !message.isEmpty {
                            throw EngineError.server(200, message)
                        }
                        guard let choice = chunk.choices?.first else { continue }
                        if let text = choice.delta?.content, !text.isEmpty {
                            gotAny = true
                            continuation.yield(text)
                        }
                    }
                    if !gotAny {
                        // 有些网关忽略 stream=true，直接回整段 JSON
                        let whole = try await self.complete(system: system, messages: messages)
                        if !whole.isEmpty { continuation.yield(whole) }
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

    // MARK: 非流式（连接测试 / 兜底）

    private struct Completion: Decodable {
        struct Choice: Decodable {
            struct Msg: Decodable { let content: String? }
            let message: Msg?
        }
        let choices: [Choice]?
    }

    func complete(system: String, messages: [ChatMessage]) async throws -> String {
        let req = try makeRequest(stream: false, system: system, messages: messages)
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw EngineError.transport("没有拿到有效响应")
        }
        guard http.statusCode == 200 else {
            throw EngineError.server(http.statusCode, Self.trimErrorMessage(String(data: data, encoding: .utf8) ?? ""))
        }
        let decoded = try JSONDecoder().decode(Completion.self, from: data)
        return decoded.choices?.first?.message?.content ?? ""
    }

    /// 轻量连通性检查：发一句话，只允许 1 token。
    func ping() async throws -> String {
        var probe = profile
        probe.maxTokens = 16
        let client = OpenAIClient(profile: probe, session: session)
        let reply = try await client.complete(
            system: "只回复两个字：在线",
            messages: [ChatMessage(role: .user, content: "在吗？")]
        )
        let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "连接成功（返回空内容）" : trimmed
    }

    private static func trimErrorMessage(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("data:") { text = String(text.dropFirst(5)) }
        if text.count > 400 { text = String(text.prefix(400)) + "…" }
        return text.replacingOccurrences(of: "\n", with: " ")
    }
}
