import Foundation
import Combine

/// 账号状态：对接独立登录服务（glasschat-auth），与 sub2api 用户表隔离。
@MainActor
final class AuthStore: ObservableObject {
    static let shared = AuthStore()

    @Published private(set) var user: APIUser?
    @Published private(set) var token: String?
    @Published private(set) var busy = false
    @Published private(set) var loadingCaptcha = false
    @Published private(set) var online: Bool?

    @Published var error: String?
    @Published var info: String?

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Keys.url) }
    }

    private enum Keys {
        static let url = "server.url"
        static let token = "server.token"
        static let userJSON = "server.user"
    }

    var isConfigured: Bool { !serverURL.trimmingCharacters(in: .whitespaces).isEmpty }
    var isLoggedIn: Bool { token != nil }

    init() {
        let saved = UserDefaults.standard.string(forKey: Keys.url)
        serverURL = (saved?.isEmpty == false) ? saved! : ServerAPI.defaultBase
        token = UserDefaults.standard.string(forKey: Keys.token)
        if let raw = UserDefaults.standard.data(forKey: Keys.userJSON) {
            user = try? JSONDecoder().decode(APIUser.self, from: raw)
        }
    }

    private var api: ServerAPI { ServerAPI(baseURL: serverURL, token: token) }

    private func persist() {
        UserDefaults.standard.set(token, forKey: Keys.token)
        if let user, let data = try? JSONEncoder().encode(user) {
            UserDefaults.standard.set(data, forKey: Keys.userJSON)
        } else {
            UserDefaults.standard.removeObject(forKey: Keys.userJSON)
        }
    }

    // MARK: 连通性

    func ping() async {
        do {
            online = try await api.health()
            if online == true {
                error = nil
            } else {
                error = "服务器返回异常"
            }
        } catch {
            online = false
            self.error = "连不上服务器：\(error.localizedDescription)"
        }
    }

    // MARK: 验证码

    func loadCaptcha() async -> CaptchaChallenge? {
        loadingCaptcha = true
        defer { loadingCaptcha = false }
        do {
            let c = try await api.captcha()
            online = true
            return c
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    // MARK: 登录 / 注册

    func login(email: String, password: String, captcha: CaptchaChallenge, offset: Double) async -> Bool {
        await perform { [self] in
            let res = try await self.api.login(email: email, password: password,
                                               captchaId: captcha.id, offset: offset)
            self.apply(res)
        }
    }

    func register(email: String, password: String, captcha: CaptchaChallenge, offset: Double) async -> Bool {
        await perform { [self] in
            let res = try await self.api.register(email: email, password: password,
                                                  captchaId: captcha.id, offset: offset)
            self.apply(res)
        }
    }

    private func apply(_ res: AuthResponse) {
        token = res.token
        user = res.user
        persist()
        Haptics.success()
    }

    private func perform(_ work: @escaping () async throws -> Void) async -> Bool {
        busy = true
        error = nil
        info = nil
        defer { busy = false }
        do {
            try await work()
            return true
        } catch {
            self.error = error.localizedDescription
            Haptics.warning()
            return false
        }
    }

    func logout() {
        token = nil
        user = nil
        persist()
        info = "已退出登录"
    }

    func refreshMe() async {
        guard isLoggedIn else { return }
        do {
            user = try await api.me()
            persist()
        } catch {
            if case ServerError.unauthorized = error { logout() }
        }
    }
}
