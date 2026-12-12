import Foundation
import Combine

/// 账号状态：token、当前用户、服务器地址，以及和本地对话的同步。
@MainActor
final class AuthStore: ObservableObject {
    static let shared = AuthStore()

    @Published private(set) var user: APIUser?
    @Published private(set) var token: String?
    @Published private(set) var busy = false
    @Published var error: String?
    @Published var info: String?

    /// 服务器地址（用户可改），存 UserDefaults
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
        serverURL = UserDefaults.standard.string(forKey: Keys.url) ?? ""
        token = UserDefaults.standard.string(forKey: Keys.token)
        if let raw = UserDefaults.standard.data(forKey: Keys.userJSON) {
            user = try? JSONDecoder().decode(APIUser.self, from: raw)
        }
    }

    var api: ServerAPI { ServerAPI(baseURL: serverURL, token: token) }

    private func persist() {
        UserDefaults.standard.set(token, forKey: Keys.token)
        if let user, let data = try? JSONEncoder().encode(user) {
            UserDefaults.standard.set(data, forKey: Keys.userJSON)
        } else {
            UserDefaults.standard.removeObject(forKey: Keys.userJSON)
        }
    }

    // MARK: 认证

    func loadCaptcha() async -> CaptchaChallenge? {
        guard isConfigured else {
            error = ServerError.notConfigured.localizedDescription
            return nil
        }
        do {
            return try await API().captcha()
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    private func API() -> ServerAPI { ServerAPI(baseURL: serverURL, token: token) }

    func login(email: String, password: String, captcha: CaptchaChallenge, offset: Double) async -> Bool {
        await perform { [self] in
            let res = try await API().login(email: email, password: password,
                                            captchaId: captcha.id, offset: offset)
            self.apply(res)
        }
    }

    func register(email: String, password: String, captcha: CaptchaChallenge, offset: Double) async -> Bool {
        await perform { [self] in
            let res = try await API().register(email: email, password: password,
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
            user = try await API().me()
            persist()
        } catch {
            if case ServerError.unauthorized = error { logout() }
        }
    }

    // MARK: 同步

    /// 先上传本地，再把服务端全量拉回来合并（以 updatedAt 较新的为准）。
    func sync(with store: ChatStore) async {
        guard isLoggedIn else {
            error = "先登录才能同步"
            return
        }
        busy = true
        error = nil
        info = nil
        defer { busy = false }

        do {
            let local = store.sortedConversations
            let merged = try await API().sync(local)
            store.mergeFromServer(merged)
            info = "同步完成，服务端 \(merged.count) 个对话"
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
