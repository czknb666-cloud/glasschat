import SwiftUI
import Combine

/// 服务商与外观设置。落盘到 Application Support/settings.json。
@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: AppSettings {
        didSet { scheduleSave() }
    }

    private var saveTask: Task<Void, Never>?

    init() {
        if let loaded = JSONStore.load(AppSettings.self, from: AppPaths.settingsFile) {
            settings = loaded
        } else {
            settings = AppSettings()
        }
    }

    // MARK: 服务商

    var providers: [ProviderProfile] { settings.providers }

    func provider(id: UUID?) -> ProviderProfile? {
        guard let id else { return nil }
        return settings.providers.first { $0.id == id }
    }

    func upsert(_ profile: ProviderProfile) {
        if let idx = settings.providers.firstIndex(where: { $0.id == profile.id }) {
            settings.providers[idx] = profile
        } else {
            settings.providers.append(profile)
        }
    }

    func remove(_ profile: ProviderProfile) {
        settings.providers.removeAll { $0.id == profile.id }
        if case .remote(let id)? = settings.defaultTarget, id == profile.id {
            settings.defaultTarget = nil
        }
    }

    /// 当前默认后端：优先用户选择，其次第一个填了 key 的服务商，最后端侧模型。
    func resolvedDefaultTarget() -> ModelTarget? {
        if let target = settings.defaultTarget { return target }
        if let withKey = settings.providers.first(where: { !$0.apiKey.isEmpty || $0.isLAN }) {
            return .remote(providerID: withKey.id)
        }
        return nil
    }

    func displayName(for target: ModelTarget?) -> String {
        guard let target else { return "未选择" }
        switch target {
        case .remote(let id):
            return provider(id: id)?.name ?? "已删除的服务商"
        case .appleOnDevice:
            return "Apple 端侧模型"
        case .localFile(let modelID):
            return LocalModelCatalog.model(id: modelID)?.shortName ?? modelID
        }
    }

    func subtitle(for target: ModelTarget?) -> String {
        guard let target else { return "去设置里挑一个" }
        switch target {
        case .remote(let id):
            return provider(id: id)?.model ?? "—"
        case .appleOnDevice:
            return "系统内置 · 离线可用"
        case .localFile(let modelID):
            return LocalModelCatalog.model(id: modelID)?.params ?? "GGUF"
        }
    }

    func systemPrompt(for target: ModelTarget?) -> String {
        guard let target else { return "你是一个中文助手，回答简洁、准确。" }
        switch target {
        case .remote(let id):
            let prompt = provider(id: id)?.systemPrompt ?? ""
            return prompt.isEmpty ? "你是一个中文助手，回答简洁、准确。" : prompt
        case .appleOnDevice:
            return "你是一个中文助手，回答简洁、准确。"
        case .localFile:
            return "你是一个中文助手，回答简洁、准确。"
        }
    }

    // MARK: 落盘
    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = settings
        saveTask = Task { [snapshot] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            JSONStore.save(snapshot, to: AppPaths.settingsFile)
        }
    }

    func flush() {
        JSONStore.save(settings, to: AppPaths.settingsFile)
    }
}
