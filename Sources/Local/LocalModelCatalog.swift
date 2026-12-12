import Foundation

// MARK: - 下载源

enum DownloadHost: String, CaseIterable, Codable, Identifiable {
    case modelScope
    case huggingFace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .modelScope: return "魔搭"
        case .huggingFace: return "HuggingFace"
        }
    }

    var detail: String {
        switch self {
        case .modelScope: return "国内直连，速度快"
        case .huggingFace: return "海外，可能需要代理"
        }
    }

    var symbol: String {
        switch self {
        case .modelScope: return "bolt.horizontal.fill"
        case .huggingFace: return "globe.asia.australia.fill"
        }
    }
}

/// 用户偏好：自动（魔搭优先，失败切 HF）/ 只用某一个
enum DownloadPreference: String, CaseIterable, Codable, Identifiable {
    case auto
    case modelScope
    case huggingFace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "自动"
        case .modelScope: return "只用魔搭"
        case .huggingFace: return "只用 HF"
        }
    }
}

struct DownloadSource: Hashable {
    let host: DownloadHost
    let url: URL
}

// MARK: - 模型

/// App 内置可下载的本地模型清单（GGUF，llama.cpp 格式）。
/// 同一个仓库在魔搭和 HuggingFace 上路径一致，只是接口域名不同。
struct LocalModel: Identifiable, Hashable {
    let id: String
    let shortName: String
    let displayName: String
    let author: String
    let params: String
    let quantization: String
    let approxBytes: Int64
    let repo: String        // 例如 bartowski/Qwen2.5-0.5B-Instruct-GGUF
    let file: String        // 例如 Qwen2.5-0.5B-Instruct-Q4_K_M.gguf
    let note: String
    let contextNote: String
    /// 主色（用于图标底纹）
    let tintKey: String
    /// 是否随 App 一起打包（用 Bundle.main 里的 bundled.gguf）
    var isBundled: Bool = false

    var fileName: String { "\(id).gguf" }

    var sizeText: String { Format.bytes(approxBytes) }

    func sources(preference: DownloadPreference) -> [DownloadSource] {
        let ms = DownloadSource(
            host: .modelScope,
            url: URL(string: "https://www.modelscope.cn/api/v1/models/\(repo)/repo?Revision=master&FilePath=\(file)")!
        )
        let hf = DownloadSource(
            host: .huggingFace,
            url: URL(string: "https://huggingface.co/\(repo)/resolve/main/\(file)")!
        )
        switch preference {
        case .auto: return [ms, hf]
        case .modelScope: return [ms]
        case .huggingFace: return [hf]
        }
    }
}

/// 模型文件的实际位置：内置的走 Bundle，下载的走沙盒
enum LocalModelFile {
    static let bundledResource = "bundled"

    static var bundledURL: URL? {
        Bundle.main.url(forResource: bundledResource, withExtension: "gguf")
    }

    static func url(for model: LocalModel) -> URL {
        if model.isBundled, let bundled = bundledURL {
            return bundled
        }
        return AppPaths.models.appendingPathComponent(model.fileName)
    }
}

enum LocalModelCatalog {
    /// 随包内置的模型 id
    static let bundledID = "bundled-qwen2.5-0.5b"

    /// 体积从小到大：新机先跑通链路
    static let all: [LocalModel] = [
        LocalModel(
            id: bundledID,
            shortName: "Qwen2.5 0.5B（内置）",
            displayName: "Qwen2.5 0.5B Instruct · 随包安装",
            author: "阿里通义",
            params: "0.5B",
            quantization: "Q4_K_M",
            approxBytes: 398_000_000,
            repo: "bartowski/Qwen2.5-0.5B-Instruct-GGUF",
            file: "Qwen2.5-0.5B-Instruct-Q4_K_M.gguf",
            note: "已打包进 App，装完即可离线对话",
            contextNote: "32K 上下文",
            tintKey: "accent",
            isBundled: true
        ),
        LocalModel(
            id: "qwen2.5-0.5b-instruct-q4km",
            shortName: "Qwen2.5 0.5B",
            displayName: "Qwen2.5 0.5B Instruct",
            author: "阿里通义",
            params: "0.5B",
            quantization: "Q4_K_M",
            approxBytes: 398_000_000,
            repo: "bartowski/Qwen2.5-0.5B-Instruct-GGUF",
            file: "Qwen2.5-0.5B-Instruct-Q4_K_M.gguf",
            note: "最小可用，老机型也能跑",
            contextNote: "32K 上下文",
            tintKey: "violet"
        ),
        LocalModel(
            id: "llama-3.2-1b-instruct-q4km",
            shortName: "Llama 3.2 1B",
            displayName: "Llama 3.2 1B Instruct",
            author: "Meta",
            params: "1.1B",
            quantization: "Q4_K_M",
            approxBytes: 808_000_000,
            repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
            file: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
            note: "英文强，中文一般，速度很快",
            contextNote: "128K 训练上下文",
            tintKey: "mint"
        ),
        LocalModel(
            id: "qwen2.5-1.5b-instruct-q4km",
            shortName: "Qwen2.5 1.5B",
            displayName: "Qwen2.5 1.5B Instruct",
            author: "阿里通义",
            params: "1.5B",
            quantization: "Q4_K_M",
            approxBytes: 986_000_000,
            repo: "bartowski/Qwen2.5-1.5B-Instruct-GGUF",
            file: "Qwen2.5-1.5B-Instruct-Q4_K_M.gguf",
            note: "中文与推理的平衡点，日常推荐",
            contextNote: "32K 上下文",
            tintKey: "accent"
        ),
        LocalModel(
            id: "gemma-2-2b-it-q4km",
            shortName: "Gemma 2 2B",
            displayName: "Gemma 2 2B Instruct",
            author: "Google",
            params: "2B",
            quantization: "Q4_K_M",
            approxBytes: 1_710_000_000,
            repo: "bartowski/gemma-2-2b-it-GGUF",
            file: "gemma-2-2b-it-Q4_K_M.gguf",
            note: "质量最好，需要 8GB 内存",
            contextNote: "8K 上下文",
            tintKey: "amber"
        )
    ]

    static func model(id: String) -> LocalModel? {
        all.first { $0.id == id }
    }
}
