import Foundation

// MARK: - 独立登录服务（glasschat-auth）的客户端
//
// 服务地址：https://chenapi.cyou/glasschat-api  →  Caddy → 127.0.0.1:8788
// 用户表与 sub2api 完全隔离。

struct CaptchaChallenge: Codable, Hashable {
    let id: String
    let target: Double
    let tolerance: Double
    let expiresIn: Int
}

struct APIUser: Codable, Identifiable, Hashable {
    let id: String
    let email: String
    let username: String?
}

struct AuthResponse: Codable {
    let token: String
    let user: APIUser
}

struct MeResponse: Codable {
    let user: APIUser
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
        case .server(_, let msg): return msg.isEmpty ? "服务器拒绝了请求" : msg
        case .transport(let msg): return msg
        }
    }
}

struct ServerAPI {
    let baseURL: String
    var token: String?

    static let defaultBase = "https://chenapi.cyou/glasschat-api"

    private var normalized: String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s.isEmpty ? ServerAPI.defaultBase : s
    }

    private func makeURL(_ path: String) throws -> URL {
        guard let url = URL(string: normalized + path), url.scheme != nil, url.host != nil else {
            throw ServerError.badURL
        }
        return url
    }

    private func send<T: Decodable>(_ path: String,
                                    method: String = "GET",
                                    json: [String: Any]? = nil,
                                    as type: T.Type) async throws -> T {
        var req = URLRequest(url: try makeURL(path))
        req.httpMethod = method
        req.timeoutInterval = 25
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let json {
            req.httpBody = try? JSONSerialization.data(withJSONObject: json)
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw ServerError.transport("没有拿到有效响应")
        }
        if http.statusCode == 401 { throw ServerError.unauthorized }

        if (200..<300).contains(http.statusCode) {
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw ServerError.transport("返回格式不对：\(error.localizedDescription)")
            }
        }
        let message = (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.error ?? ""
        throw ServerError.server(http.statusCode, message)
    }

    // MARK: 接口

    func captcha() async throws -> CaptchaChallenge {
        try await send("/auth/captcha", method: "POST", json: [:], as: CaptchaChallenge.self)
    }

    private func credentials(email: String, password: String, captchaId: String, offset: Double) -> [String: Any] {
        ["email": email, "password": password, "captchaId": captchaId, "offset": offset]
    }

    func register(email: String, password: String, captchaId: String, offset: Double) async throws -> AuthResponse {
        try await send("/auth/register", method: "POST",
                       json: credentials(email: email, password: password, captchaId: captchaId, offset: offset),
                       as: AuthResponse.self)
    }

    func login(email: String, password: String, captchaId: String, offset: Double) async throws -> AuthResponse {
        try await send("/auth/login", method: "POST",
                       json: credentials(email: email, password: password, captchaId: captchaId, offset: offset),
                       as: AuthResponse.self)
    }

    func me() async throws -> APIUser {
        try await send("/me", as: MeResponse.self).user
    }

    func health() async throws -> Bool {
        struct Health: Codable { let ok: Bool }
        return try await send("/health", as: Health.self).ok
    }
}
