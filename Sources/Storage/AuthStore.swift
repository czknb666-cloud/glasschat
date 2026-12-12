import Foundation
import Combine

/// 账号状态：直接对接你自己的 sub2api 服务器（chenapi.cyou）。
@MainActor
final class AuthStore: ObservableObject {
    static let shared = AuthStore()

    @Published private(set) var user: APIUser?
    @Published private(set) var token: String?
    @Published private(set) var busy = false
    @Published private(set) var sendingCode = false
    @Published private(set) var cooldown = 0

    @Published var error: String?
    @Published var info: String?

    /// 站点信息（读取服务端 /settings/public）
    @Published private(set) var siteName: String?
    @Published private(set) var registrationEnabled = true
    @Published private(set) var emailVerifyEnabled = true
    @Published private(set) var captchaEnabled = false
    @Published private(set) var serverVersion: String?

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Keys.url) }
    }

    private enum Keys {
        static let url = "server.url"
        static let token = "server.token"
        static let userJSON = "server.user"
    }

    private var cooldownTask: Task<Void, Never>?

    var isConfigured: Bool { !serverURL.trimmingCharacters(in: .whitespaces).isEmpty }
    var isLoggedIn: Bool { token != nil }

    init() {
        serverURL = UserDefaults.standard.string(forKey: Keys.url) ?? ServerAPI.defaultBase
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

    // MARK: 站点信息

    func loadSettings() async {
        do {
            let s = try await ServerAPI(baseURL: serverURL).publicSettings()
            siteName = s.site_name
            registrationEnabled = s.registration_enabled ?? true
            emailVerifyEnabled = s.email_verify_enabled ?? true
            captchaEnabled = (s.turnstile_enabled ?? false) || (s.tencent_captcha_enabled ?? false)
            serverVersion = s.version
            if let base = s.api_base_url, !base.isEmpty, serverURL.isEmpty {
                serverURL = base
            }
            error = nil
        } catch {
            self.error = "连不上服务器：\(error.localizedDescription)"
        }
    }

    // MARK: 验证码

    func sendVerifyCode(email: String) async {
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mail.isEmpty else {
            error = "先填邮箱"
            return
        }
        guard cooldown == 0, !sendingCode else { return }

        sendingCode = true
        error = nil
        info = nil
        defer { sendingCode = false }

        do {
            try await api.sendVerifyCode(email: mail)
            info = "验证码已发送到 \(mail)"
            startCooldown(60)
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.warning()
        }
    }

    private func startCooldown(_ seconds: Int) {
        cooldown = seconds
        cooldownTask?.cancel()
        cooldownTask = Task { [weak self] in
            while let self, self.cooldown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self.cooldown -= 1
            }
        }
    }

    // MARK: 登录 / 注册

    func login(email: String, password: String) async -> Bool {
        await perform {
            let res = try await self.api.login(email: email, password: password)
            self.apply(res)
        }
    }

    func register(email: String, password: String, verifyCode: String) async -> Bool {
        await perform {
            let res = try await self.api.register(email: email, password: password, verifyCode: verifyCode)
            self.apply(res)
        }
    }

    private func apply(_ res: AuthPayload) {
        token = res.access_token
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
        let old = api
        token = nil
        user = nil
        persist()
        info = "已退出登录"
        Task { await old.logout() }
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
