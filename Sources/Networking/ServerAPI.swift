import Foundation

// MARK: - 服务端模型

struct APIUser: Codable, Identifiable, Hashable {
    let id: String
    let email: String
}

struct CaptchaChallenge: Codable, Hashable {
    let id: String
    let target: Double        // 0~1，滑块应该停在的位置
    let tolerance: Double     // 允许误差
    let expiresIn: Int
}

struct AuthResponse: Codable {
    let token: String
    let user: APIUser
}

struct ConversationsResponse: Codable {
    let conversations: [Conversation]
}

struct APIErrorBody: Codable {
    let error: String?
}

enum ServerError: LocalizedError {
    case notConfigured
    case badURL
    case unauthorized
    case server(Int, String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "还没有填服务器地址"
        case .badURL: return "服务器地址格式不对（要 http(s):// 开头）"
        case .unauthorized: return "登录已过期，请重新登录"
        case .server(let code, let msg): return msg.isEmpty ? "服务器返回 \(code)" : msg
        case .transport(let msg): return msg
        }
    }
}

// MARK: - 客户端

struct ServerAPI {
    let baseURL: String
    var token: String?

    private var normalized: String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private func makeURL(_ path: String) throws -> URL {
        guard !normalized.isEmpty else { throw ServerError.notConfigured }
        guard let url = URL(string: normalized + path), url.scheme != nil, url.host != nil else {
            throw ServerError.badURL
        }
        return url
    }

    /// 服务端收发都用 ISO8601 日期，和本地 JSONStore 保持一致
    static let isoDecoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static let isoEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private func send<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: Data? = nil,
        as type: T.Type
    ) async throws -> T {
        var req = URLRequest(url: try makeURL(path))
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw ServerError.transport("没有拿到有效响应")
        }
        if http.statusCode == 401 { throw ServerError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.error ?? ""
            throw ServerError.server(http.statusCode, message)
        }
        do {
            return try ServerAPI.isoDecoder.decode(T.self, from: data)
        } catch {
            throw ServerError.transport("返回格式不对：\(error.localizedDescription)")
        }
    }

    // MARK: 接口

    func captcha() async throws -> CaptchaChallenge {
        try await send("/api/auth/captcha", method: "POST", body: Data("{}".utf8), as: CaptchaChallenge.self)
    }

    private func credentials(email: String, password: String, captchaId: String, offset: Double) -> Data {
        let payload: [String: Any] = [
            "email": email,
            "password": password,
            "captchaId": captchaId,
            "offset": offset
        ]
        return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }

    func register(email: String, password: String, captchaId: String, offset: Double) async throws -> AuthResponse {
        try await send("/api/auth/register", method: "POST",
                       body: credentials(email: email, password: password, captchaId: captchaId, offset: offset),
                       as: AuthResponse.self)
    }

    func login(email: String, password: String, captchaId: String, offset: Double) async throws -> AuthResponse {
        try await send("/api/auth/login", method: "POST",
                       body: credentials(email: email, password: password, captchaId: captchaId, offset: offset),
                       as: AuthResponse.self)
    }

    struct MeResponse: Codable { let user: APIUser }

    func me() async throws -> APIUser {
        try await send("/api/me", as: MeResponse.self).user
    }

    func conversations() async throws -> [Conversation] {
        try await send("/api/conversations", as: ConversationsResponse.self).conversations
    }

    func sync(_ list: [Conversation]) async throws -> [Conversation] {
        let body = try ServerAPI.isoEncoder.encode(SyncBody(conversations: list))
        return try await send("/api/conversations/sync", method: "POST", body: body, as: ConversationsResponse.self).conversations
    }

    private struct SyncBody: Encodable {
        let conversations: [Conversation]
    }
}
