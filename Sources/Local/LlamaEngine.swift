import Foundation

// MARK: - llama.cpp 本地推理
//
// 默认构建不含可执行部分：需要静态库 + 桥接头，编译标志 LOCAL_LLAMA。
// 与当前 llama.cpp master 的 C API 对齐。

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
        // 用 makeStream() 而不是尾随闭包构造：后者在含大量 C 调用的闭包里
        // 会和 init(unfolding:) 重载打架。
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()

        let task = Task { [model] in
            let path = LocalModelFile.url(for: model).path
            guard FileManager.default.fileExists(atPath: path) else {
                continuation.finish(throwing: EngineError.unavailable("模型文件不存在，请先下载"))
                return
            }

            llama_backend_init()
            defer { llama_backend_free() }

            var mparams = llama_model_default_params()
            mparams.n_gpu_layers = 999
            // 注意：新版 llama.cpp 已移除 llama_model_params.use_mmap（默认开）

            guard let rawModel = llama_model_load_from_file(path, mparams) else {
                continuation.finish(throwing: EngineError.unavailable("模型加载失败（文件不完整或量化格式不支持）"))
                return
            }
            defer { llama_model_free(rawModel) }

            let trained = Int(llama_model_n_ctx_train(rawModel))
            var cparams = llama_context_default_params()
            cparams.n_ctx = UInt32(max(512, min(4096, trained)))
            cparams.n_batch = 256
            cparams.n_threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))

            guard let ctx = llama_init_from_model(rawModel, cparams) else {
                continuation.finish(throwing: EngineError.unavailable("上下文分配失败，设备内存不足"))
                return
            }
            defer { llama_free(ctx) }

            let vocab = llama_model_get_vocab(rawModel)
            let prompt = LlamaEngine.buildPrompt(system: system, messages: messages)

            var tokens = LlamaEngine.tokenize(prompt, vocab: vocab, addSpecial: true)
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

            var pendingBytes: [UInt8] = []
            var generated = 0
            let maxNew = 512

            while generated < maxNew {
                if Task.isCancelled { break }

                var id = llama_sampler_sample(chain, ctx, -1)
                if llama_vocab_is_eog(vocab, id) { break }

                // 注意：token 是按字节切的，一个汉字会被拆到多个 token 里，
                // 必须攒够完整的 UTF-8 序列再输出，否则就是满屏乱码。
                if let cstr = llama_vocab_get_text(vocab, id) {
                    let len = strlen(cstr)
                    if len > 0 {
                        let raw = UnsafeRawPointer(cstr).assumingMemoryBound(to: UInt8.self)
                        pendingBytes.append(contentsOf: UnsafeBufferPointer(start: raw, count: len))
                        if let text = LlamaEngine.takeValidUTF8(&pendingBytes), !text.isEmpty {
                            continuation.yield(text)
                        }
                    }
                }

                var next = id
                batch = llama_batch_get_one(&next, 1)
                if llama_decode(ctx, batch) != 0 { break }
                generated += 1
            }

            if let rest = LlamaEngine.takeValidUTF8(&pendingBytes), !rest.isEmpty {
                continuation.yield(rest)
            }

            continuation.finish()
        }

        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    // MARK: 工具

    /// 从字节缓冲区里取出一段可安全解码的 UTF-8 前缀，剩余不完整字节留到下一轮。
    /// 中文一个字 3 字节，常被切在两个 token 之间，直接 String(cString:) 就会变乱码。
    static func takeValidUTF8(_ buffer: inout [UInt8]) -> String? {
        guard !buffer.isEmpty else { return nil }
        var cut = buffer.count
        var tries = 0
        while cut > 0 && tries < 4 {
            if let s = String(bytes: buffer[0..<cut], encoding: .utf8) {
                buffer.removeFirst(cut)
                return s
            }
            cut -= 1
            tries += 1
        }
        return nil
    }

    private static func tokenize(_ text: String, vocab: OpaquePointer?, addSpecial: Bool) -> [llama_token] {
        // 第一个参数是 const char *，直接传 Swift String 即可隐式转换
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
