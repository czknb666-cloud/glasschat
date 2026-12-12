import Foundation

// MARK: - 服务端模型（对齐 sub2api v0.2.26）

/// sub2api 统一响应包：{ code, message, data }
struct APIEnvelope<T: Decodable>: Decodable {
    let code: Int?
    let message: String?
    let data: T?
}

struct APIUser: Codable, Identifiable, Hashable {
    let id: String
    let email: String
    let username: String?

    enum CodingKeys: String, CodingKey {
        case id, email, username
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // id 可能是数字也可能是字符串
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let i = try? c.decode(Int.self, forKey: .id) {
            id = String(i)
        } else {
            id = UUID().uuidString
        }
        email = (try? c.decode(String.self, forKey: .email)) ?? ""
        username = try? c.decode(String.self, forKey: .username)
    }

    init(id: String, email: String, username: String? = nil) {
        self.id = id
        self.email = email
        self.username = username
    }
}

struct AuthPayload: Codable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int?
    let token_type: String?
    let user: APIUser
}

struct PublicSettings: Codable {
    let site_name: String?
    let api_base_url: String?
    let registration_enabled: Bool?
    let email_verify_enabled: Bool?
    let turnstile_enabled: Bool?
    let turnstile_site_key: String?
    let tencent_captcha_enabled: Bool?
    let version: String?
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

// MARK: - 客户端

struct ServerAPI {
    let baseURL: String
    var token: String?

    static let defaultBase = "https://chenapi.cyou"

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

    /// 发请求并拆 sub2api 的 { code, message, data } 信封
    private func call<T: Decodable>(_ path: String,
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

        let decoder = JSONDecoder()
        // 先按信封解
        if let env = try? decoder.decode(APIEnvelope<T>.self, from: data) {
            if let payload = env.data {
                return payload
            }
            let msg = env.message ?? (env.code == 0 ? "" : "服务器返回 code=\(env.code ?? -1)")
            throw ServerError.server(http.statusCode, msg)
        }
        // 再按无信封解（部分接口直接返回对象）
        if (200..<300).contains(http.statusCode), let direct = try? decoder.decode(T.self, from: data) {
            return direct
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        throw ServerError.server(http.statusCode, String(raw.prefix(200)))
    }

    // MARK: 公共配置

    func publicSettings() async throws -> PublicSettings {
        try await call("/api/v1/settings/public", as: PublicSettings.self)
    }

    // MARK: 认证

    private struct Empty: Codable {}

    func sendVerifyCode(email: String) async throws {
        _ = try await call("/api/v1/auth/send-verify-code",
                           method: "POST",
                           json: ["email": email],
                           as: Empty.self)
    }

    func login(email: String, password: String) async throws -> AuthPayload {
        try await call("/api/v1/auth/login",
                       method: "POST",
                       json: ["email": email, "password": password],
                       as: AuthPayload.self)
    }

    func register(email: String, password: String, verifyCode: String) async throws -> AuthPayload {
        try await call("/api/v1/auth/register",
                       method: "POST",
                       json: ["email": email, "password": password, "verify_code": verifyCode],
                       as: AuthPayload.self)
    }

    func me() async throws -> APIUser {
        try await call("/api/v1/auth/me", as: APIUser.self)
    }

    func logout() async {
        _ = try? await call("/api/v1/auth/logout", method: "POST", as: Empty.self)
    }
}
