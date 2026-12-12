import Foundation

/// App 内置可下载的本地模型清单（GGUF，llama.cpp 格式）。
/// 想加模型直接往 all 里塞一条即可，UI 自动出现。
struct LocalModel: Identifiable, Hashable {
    let id: String
    let shortName: String
    let displayName: String
    let author: String
    let params: String
    let quantization: String
    let approxBytes: Int64
    let downloadURL: URL
    let note: String
    let contextNote: String

    var fileName: String { "\(id).gguf" }
}

enum LocalModelCatalog {
    /// 排序：体积从小到大，便于新机先跑通
    static let all: [LocalModel] = [
        LocalModel(
            id: "qwen2.5-0.5b-instruct-q4km",
            shortName: "Qwen2.5 0.5B",
            displayName: "Qwen2.5 0.5B Instruct",
            author: "阿里通义",
            params: "0.5B",
            quantization: "Q4_K_M",
            approxBytes: 398_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/Qwen2.5-0.5B-Instruct-Q4_K_M.gguf")!,
            note: "最小可用，老机型也能跑，适合先验证链路。",
            contextNote: "约 32K 上下文 · 中文还行"
        ),
        LocalModel(
            id: "llama-3.2-1b-instruct-q4km",
            shortName: "Llama 3.2 1B",
            displayName: "Llama 3.2 1B Instruct",
            author: "Meta",
            params: "1.1B",
            quantization: "Q4_K_M",
            approxBytes: 808_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
            note: "英文强，中文一般，速度很快。",
            contextNote: "128K 训练上下文 · 英文优先"
        ),
        LocalModel(
            id: "qwen2.5-1.5b-instruct-q4km",
            shortName: "Qwen2.5 1.5B",
            displayName: "Qwen2.5 1.5B Instruct",
            author: "阿里通义",
            params: "1.5B",
            quantization: "Q4_K_M",
            approxBytes: 986_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/Qwen2.5-1.5B-Instruct-Q4_K_M.gguf")!,
            note: "中文与推理的平衡点，日常对话推荐。",
            contextNote: "32K 上下文 · 中英俱佳"
        ),
        LocalModel(
            id: "gemma-2-2b-it-q4km",
            shortName: "Gemma 2 2B",
            displayName: "Gemma 2 2B Instruct",
            author: "Google",
            params: "2B",
            quantization: "Q4_K_M",
            approxBytes: 1_710_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/gemma-2-2b-it-GGUF/resolve/main/gemma-2-2b-it-Q4_K_M.gguf")!,
            note: "质量更好，需要 8GB 以上内存的设备。",
            contextNote: "8K 上下文 · 8GB 内存起步"
        )
    ]

    static func model(id: String) -> LocalModel? {
        all.first { $0.id == id }
    }
}
