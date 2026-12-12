import Foundation
import Combine

/// 从自己的服务器读版本清单，发现新版就提示。
/// 清单地址：https://chenapi.cyou/ipa/latest.json
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    static let manifestURL = "https://chenapi.cyou/ipa/latest.json"

    struct Info: Codable, Equatable {
        let version: String
        let build: Int
        let url: String
        let notes: [String]?
        let released: String?
        let size: Int64?
    }

    @Published private(set) var latest: Info?
    @Published private(set) var checking = false
    @Published private(set) var lastError: String?
    @Published var dismissedBuild: Int?

    private enum Keys {
        static let dismissed = "update.dismissedBuild"
    }

    /// 当前包信息
    static var currentBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    var hasUpdate: Bool {
        guard let latest else { return false }
        return latest.build > UpdateChecker.currentBuild && dismissedBuild != latest.build
    }

    init() {
        let d = UserDefaults.standard.integer(forKey: Keys.dismissed)
        dismissedBuild = d == 0 ? nil : d
    }

    func dismiss() {
        guard let latest else { return }
        dismissedBuild = latest.build
        UserDefaults.standard.set(latest.build, forKey: Keys.dismissed)
    }

    /// 静默检查：失败不打扰用户
    func checkSilently() async {
        await load()
    }

    /// 手动检查：给出结果反馈
    func checkManually() async -> String {
        await load()
        if let lastError { return "检查失败：\(lastError)" }
        guard let latest else { return "没有读取到版本信息" }
        if latest.build > UpdateChecker.currentBuild {
            return "发现新版本 \(latest.version)（build \(latest.build)）"
        }
        return "已是最新版本 \(UpdateChecker.currentVersion)（build \(UpdateChecker.currentBuild)）"
    }

    private func load() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        lastError = nil

        guard let url = URL(string: UpdateChecker.manifestURL) else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                lastError = "服务器返回异常"
                return
            }
            latest = try JSONDecoder().decode(Info.self, from: data)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
