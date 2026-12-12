import Foundation

// MARK: - llama.cpp 本地推理
//
// 默认构建不含该文件的可执行部分：需要 xcframework + 桥接头。
// 打开方式见 README「启用本地 GGUF 推理」，编译标志为 LOCAL_LLAMA。

#if LOCAL_LLAMA
// C 接口通过 Support/Llama-Bridging-Header.h 暴露，不需要 import 模块。

final class LlamaEngine: ChatEngine {
    let model: LocalModel
    var label: String { model.shortName + " · 本地" }
    var isLocal: Bool { true }
    var target: ModelTarget { .localFile(modelID: model.id) }

    init(model: LocalModel) {
        self.model = model
    }

    func stream(system: String, messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let path = AppPaths.models.appendingPathComponent(model.fileName).path
                    guard FileManager.default.fileExists(atPath: path) else {
                        throw EngineError.unavailable("模型文件不存在，请先下载")
                    }

                    llama_backend_init()
                    var mparams = llama_model_default_params()
                    mparams.n_gpu_layers = 999   // Metal 全量卸载
                    mparams.use_mmap = true

                    guard let rawModel = llama_load_model_from_file(path, mparams) else {
                        throw EngineError.unavailable("模型加载失败（文件可能不完整或量化格式不支持）")
                    }
                    defer {
                        llama_free_model(rawModel)
                        llama_backend_free()
                    }

                    // 上下文按模型训练长度收缩，避免老设备直接 OOM
                    let trained = llama_n_ctx_train(rawModel)
                    let want: UInt32 = 4096
                    var cparams = llama_context_default_params()
                    cparams.n_ctx = min(want, max(512, trained))
                    cparams.n_batch = 256
                    cparams.n_threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))

                    guard let ctx = llama_new_context_with_model(rawModel, cparams) else {
                        throw EngineError.unavailable("上下文分配失败，设备内存不足")
                    }
                    defer { llama_free(ctx) }

                    // 模板化 Prompt
                    let vocab = llama_model_get_vocab(rawModel)
                    let prompt = Self.buildPrompt(system: system, messages: messages)

                    var tokens = Self.tokenize(prompt, vocab: vocab, addBos: true)
                    let nCtx = Int(llama_n_ctx(ctx))
                    if tokens.count > nCtx - 512 {
                        tokens = Array(tokens.suffix(nCtx - 512))
                    }

                    // prefill
                    var batch = llama_batch_get_one(&tokens, Int32(tokens.count))
                    if llama_decode(ctx, batch) != 0 {
                        throw EngineError.unavailable("prefill 失败")
                    }

                    // 采样链
                    let sparams = llama_sampler_chain_default_params()
                    guard let chain = llama_sampler_chain_init(sparams) else {
                        throw EngineError.unavailable("采样器初始化失败")
                    }
                    llama_sampler_chain_add(chain, llama_sampler_init_top_k(40))
                    llama_sampler_chain_add(chain, llama_sampler_init_top_p(0.95, 1))
                    llama_sampler_chain_add(chain, llama_sampler_init_temp(0.7))
                    llama_sampler_chain_add(chain, llama_sampler_init_dist(1234))
                    defer { llama_sampler_free(chain) }

                    var generated = 0
                    let maxNew = 512
                    let eos = llama_vocab_eos(vocab)

                    while generated < maxNew {
                        if Task.isCancelled { break }

                        let id = llama_sampler_sample(chain, ctx, -1)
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
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: 工具

    private static func tokenize(_ text: String, vocab: OpaquePointer?, addBos: Bool) -> [llama_token] {
        let utf8 = Array(text.utf8)
        // 先探测所需长度
        let needed = llama_tokenize(vocab, utf8, Int32(utf8.count), nil, 0, addBos, true)
        if needed <= 0 { return [] }
        var buffer = [llama_token](repeating: 0, count: Int(needed))
        let written = llama_tokenize(vocab, utf8, Int32(utf8.count), &buffer, needed, addBos, true)
        if written <= 0 { return [] }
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
