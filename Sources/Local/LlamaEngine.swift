import Foundation

// MARK: - llama.cpp 本地推理
//
// 默认构建不含可执行部分：需要静态库 + 桥接头，编译标志 LOCAL_LLAMA。
// 与当前 llama.cpp master 的 C API 对齐（llama_model_load_from_file / llama_init_from_model）。

#if LOCAL_LLAMA

final class LlamaEngine: ChatEngine {
    let model: LocalModel
    var label: String { model.shortName + " · 本地" }
    var isLocal: Bool { true }
    var target: ModelTarget { .localFile(modelID: model.id) }

    init(model: LocalModel) {
        self.model = model
    }

    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                let path = AppPaths.models.appendingPathComponent(model.fileName).path
                guard FileManager.default.fileExists(atPath: path) else {
                    continuation.finish(throwing: EngineError.unavailable("模型文件不存在，请先下载"))
                    return
                }

                llama_backend_init()
                defer { llama_backend_free() }

                var mparams = llama_model_default_params()
                mparams.n_gpu_layers = 999          // Metal 全量卸载
                mparams.use_mmap = true

                guard let rawModel = llama_model_load_from_file(path, mparams) else {
                    continuation.finish(throwing: EngineError.unavailable("模型加载失败（文件不完整或量化格式不支持）"))
                    return
                }
                defer { llama_model_free(rawModel) }

                let trained = llama_model_n_ctx_train(rawModel)
                var cparams = llama_context_default_params()
                cparams.n_ctx = min(4096, max(512, trained))
                cparams.n_batch = 256
                cparams.n_threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))

                guard let ctx = llama_init_from_model(rawModel, cparams) else {
                    continuation.finish(throwing: EngineError.unavailable("上下文分配失败，设备内存不足"))
                    return
                }
                defer { llama_free(ctx) }

                let vocab = llama_model_get_vocab(rawModel)
                let prompt = Self.buildPrompt(system: system, messages: messages)

                var tokens = Self.tokenize(prompt, vocab: vocab, addSpecial: true)
                guard !tokens.isEmpty else {
                    continuation.finish(throwing: EngineError.unavailable("提示词分词失败"))
                    return
                }

                let nCtx = Int(llama_n_ctx(ctx))
                let budget = max(64, nCtx - 512)
                if tokens.count > budget {
                    tokens = Array(tokens.suffix(budget))
                }

                var batch = llama_batch_get_one(&tokens, Int32(tokens.count))
                if llama_decode(ctx, batch) != 0 {
                    continuation.finish(throwing: EngineError.unavailable("prefill 失败（可能是内存不足）"))
                    return
                }

                var sparams = llama_sampler_chain_default_params()
                sparams.no_perf = true
                guard let chain = llama_sampler_chain_init(sparams) else {
                    continuation.finish(throwing: EngineError.unavailable("采样器初始化失败"))
                    return
                }
                llama_sampler_chain_add(chain, llama_sampler_init_top_k(40))
                llama_sampler_chain_add(chain, llama_sampler_init_top_p(0.95, 1))
                llama_sampler_chain_add(chain, llama_sampler_init_temp(0.7))
                llama_sampler_chain_add(chain, llama_sampler_init_dist(1234))
                defer { llama_sampler_free(chain) }

                let eos = llama_vocab_eos(vocab)
                var generated = 0
                let maxNew = 512

                while generated < maxNew {
                    if Task.isCancelled { break }

                    var id = llama_sampler_sample(chain, ctx, -1)
                    if id == eos { break }

                    if let cstr = llama_vocab_get_text(vocab, id) {
                        let piece = String(cString: cstr)
                        if !piece.isEmpty { continuation.yield(piece) }
                    }

                    var next = id
                    batch = llama_batch_get_one(&next, 1)
                    if llama_decode(ctx, batch) != 0 { break }
                    generated += 1
                }

                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: 工具

    private static func tokenize(_ text: String, vocab: OpaquePointer?, addSpecial: Bool) -> [llama_token] {
        // llama_tokenize 的第一个参数是 const char *，直接传 Swift String 即可隐式转换
        var buffer = [llama_token](repeating: 0, count: 1024)
        let written = llama_tokenize(vocab,
                                     text,
                                     Int32(text.utf8.count),
                                     &buffer,
                                     Int32(buffer.count),
                                     addSpecial,
                                     true)
        guard written > 0 else { return [] }
        return Array(buffer.prefix(Int(written)))
    }

    private static func buildPrompt(system: String, messages: [ChatMessage]) -> String {
        var out = ""
        let sys = system.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty {
            out += "<|im_start|>system\n\(sys)<|im_end|>\n"
        }
        for m in messages where m.role != .system {
            let role = m.role == .user ? "user" : "assistant"
            out += "<|im_start|>\(role)\n\(m.content)<|im_end|>\n"
        }
        out += "<|im_start|>assistant\n"
        return out
    }
}
#endif
