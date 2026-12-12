import SwiftUI

struct ProviderEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ProviderProfile
    @State private var isNew: Bool
    @State private var testing = false
    @State private var testResult: (ok: Bool, text: String)?

    private let onSave: (ProviderProfile) -> Void

    init(profile: ProviderProfile?, onSave: @escaping (ProviderProfile) -> Void) {
        self.onSave = onSave
        if let profile {
            _draft = State(initialValue: profile)
            _isNew = State(initialValue: false)
        } else {
            _draft = State(initialValue: ProviderProfile(name: "自定义服务商", baseURL: "", model: ""))
            _isNew = State(initialValue: true)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        fieldBlock("名称") {
                            TextField("例如 我的中转站", text: $draft.name)
                                .textInputAutocapitalization(.never)
                        }

                        fieldBlock("服务地址", note: "填到 /v1 即可，App 会自动补全") {
                            TextField("https://api.example.com/v1", text: $draft.baseURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                        }

                        fieldBlock("API Key", note: draft.isLAN ? "局域网服务通常不需要" : "只存本机") {
                            SecureField("sk-...", text: $draft.apiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        fieldBlock("模型名", note: "要和对方接口里的 model 完全一致") {
                            TextField("例如 gpt-4o-mini", text: $draft.model)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        fieldBlock("系统提示词", note: "每次对话都会带在开头") {
                            TextField("你是一个中文助手…", text: $draft.systemPrompt, axis: .vertical)
                                .lineLimit(2...6)
                        }

                        HStack(spacing: 12) {
                            Toggle(isOn: $draft.isLAN) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("局域网服务")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    Text("Ollama / LM Studio，可免 Key")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .tint(Palette.accent)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassSurface(20)

                        sliderBlock(
                            title: "温度 \(String(format: "%.1f", draft.temperature))",
                            note: "越高越发散，0.7 适合日常",
                            value: Binding(
                                get: { draft.temperature },
                                set: { draft.temperature = $0 }
                            ),
                            range: 0...1.5
                        )

                        stepperBlock

                        testBlock

                        Button {
                            save()
                        } label: {
                            Text(isNew ? "添加" : "保存")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(colors: [Palette.accent, Palette.accent],
                                                   startPoint: .leading, endPoint: .trailing),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(draft.name.isEmpty || draft.baseURL.isEmpty || draft.model.isEmpty)
                        .opacity(draft.name.isEmpty || draft.baseURL.isEmpty || draft.model.isEmpty ? 0.5 : 1)

                        Spacer(minLength: 20)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(isNew ? "添加服务商" : "编辑服务商")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    // MARK: 子块

    private func fieldBlock<Content: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                if let note {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            content()
                .font(.system(size: 15))
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(18)
        }
    }

    private func sliderBlock(title: String, note: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Slider(value: value, in: range, step: 0.1)
                .tint(Palette.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .glassSurface(18)
        }
    }

    private var stepperBlock: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("最大输出 tokens")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text("\(draft.maxTokens)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Stepper("", value: $draft.maxTokens, in: 128...16384, step: 256)
                .labelsHidden()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(20)
    }

    private var testBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                runTest()
            } label: {
                HStack(spacing: 8) {
                    if testing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "bolt.horizontal.circle")
                    }
                    Text(testing ? "测试中…" : "测试连接")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .glassSurface(18)
            }
            .buttonStyle(.plain)
            .disabled(testing)

            if let testResult {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: testResult.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(testResult.ok ? Palette.mint : Palette.rose)
                    Text(testResult.text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface(16, tint: testResult.ok ? Palette.mint : Palette.rose)
            }
        }
    }

    // MARK: 动作

    private func save() {
        var copy = draft
        copy.name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.baseURL = copy.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.model = copy.model.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.apiKey = copy.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(copy)
        Haptics.success()
        dismiss()
    }

    private func runTest() {
        testing = true
        testResult = nil
        var probe = draft
        probe.apiKey = probe.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                let reply = try await OpenAIClient(profile: probe).ping()
                testResult = (true, "连接成功，模型回了：\(reply)")
            } catch {
                testResult = (false, error.localizedDescription)
            }
            testing = false
        }
    }
}
