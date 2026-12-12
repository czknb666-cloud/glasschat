import Foundation

/// 本地后端能力探测。把编译期开关收敛到一个地方，UI 只读这里。
enum LocalBackends {
    /// Apple 端侧模型是否可用（编译期 + 运行时都满足才算）
    static var appleOnDevice: (available: Bool, text: String) {
        #if canImport(FoundationModels) && APPLE_FM
        if #available(iOS 26.0, *) {
            let status = AppleOnDeviceEngine.status
            return (status.isAvailable, status.text)
        }
        return (false, "需要 iOS 26 及以上系统")
        #else
        return (false, "当前构建未启用（需 Xcode 26 SDK）")
        #endif
    }

    /// llama.cpp 运行时是否编进包里
    static var llamaRuntime: Bool {
        #if LOCAL_LLAMA
        return true
        #else
        return false
        #endif
    }

    static var llamaHint: String {
        llamaRuntime
            ? "内置推理引擎已就绪"
            : "当前构建未内置推理引擎：模型可以下载，运行需要启用 LOCAL_LLAMA 重新打包"
    }
}
