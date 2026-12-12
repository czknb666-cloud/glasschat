> 这份 README 是给你自己看的使用手册，不是给 App Store 审核看的。

# 光语 GlassChat · iOS 本地 AI 客户端

一个纯 SwiftUI 的 iOS 聊天 App：内置 llama.cpp 推理引擎与 Qwen2.5 0.5B 模型，装完即可离线对话；
也支持接入任意 OpenAI 协议服务商；带账号体系与滑块人机验证，可同步到你自己的服务器。

| | |
|---|---|
| Bundle ID | `com.glasschat.app` |
| 版本 | 6.0 (64) |
| 最低系统 | iOS 17.0（液态玻璃需要 iOS 26） |
| 体积 | 约 370 MB（其中 398 MB 的内置模型压成 ~365 MB） |
| 依赖 | App 零第三方依赖；后端零依赖 Node |

---

## 0. 内置模型（6.0 新增）

`Qwen2.5 0.5B Instruct Q4_K_M` 直接打进 App，**不用下载、不用联网**：

- 模型文件在 `.app/bundled.gguf`，运行时走 `Bundle.main`
- 模型页显示「Qwen2.5 0.5B（内置）· 随 App 打包 · 无需下载」，可一键设为默认
- 内置的删不掉（在 App 包里）

> 模型不进 git（单文件 >100MB 推不上 GitHub），由 CI 在打包前下载并塞进 `.app`。
> 本地构建想要内置模型，手动把 gguf 命名为 `bundled.gguf` 放到 `.app` 根目录即可。

---

## 0.5 后端与账号

`backend/server.mjs` 是一个零依赖 Node 服务：

```bash
cd glasschat/backend
PORT=8787 JWT_SECRET=<随机串> DATA_DIR=./data node server.mjs
```

接口（App 里填 `https://你的域名`，nginx 反代到 8787）：

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/auth/captcha` | 签发滑块验证码（目标位置 + 容差，2 分钟、一次性） |
| POST | `/api/auth/register` | 邮箱 + 密码 + 滑块位置 |
| POST | `/api/auth/login` | 同上 |
| GET | `/api/me` | 当前用户 |
| GET | `/api/conversations` | 拉全部对话 |
| POST | `/api/conversations/sync` | 上传本地 + 拉全量合并 |
| DELETE | `/api/conversations/:id` | 删除 |

安全：密码 scrypt 加盐、令牌 HMAC-SHA256、验证码服务端校验、对话按用户隔离。

契约自测：`node backend/test-server.mjs http://127.0.0.1:8787`（10 项，含越权与验证码重用）。

App 侧：设置 → 账号 → 填地址 → 登录/注册（拖滑块到圆圈）→ 同步对话。

## 1. 三种模型后端

### ① 第三方服务商（OpenAI 协议，走网络）

填地址 + Key + 模型名即可。App 会自动补 `/v1`，所以下面两种写法都行：

```
https://api.deepseek.com            → 自动变成 https://api.deepseek.com/v1/chat/completions
https://api.deepseek.com/v1         → 原样使用
```

内置一键预置：OpenAI、DeepSeek、月之暗面、智谱 GLM、硅基流动、Ollama（局域网）、LM Studio（局域网）。
「局域网服务」开关打开后可以不填 Key，专门给 `192.168.x.x` 上的 Ollama / LM Studio / llama.cpp server / vLLM 用。

> 协议覆盖的是 `/chat/completions` + SSE 流式。如果你的中转站只支持 `/v1/responses`，需要另加适配（在 `Sources/Networking/OpenAIClient.swift` 里加一个 endpoint）。

### ② Apple 端侧模型（完全离线，零下载）

用 iOS 26 的 Foundation Models 框架调系统内置模型。

- 要求：A17 Pro / M 系列及更新机型，系统已开启 Apple Intelligence
- 优点：不联网、不花钱、响应快、隐私最好
- 限制：上下文比云端模型短，复杂任务能力有限

编译需要 **Xcode 26 SDK**。没有的话这个后端自动隐藏，其余功能不受影响。

### ③ 本地 GGUF 模型（App 内下载 + 设备上跑）

App 内置模型清单（`Sources/Local/LocalModelCatalog.swift`），点了就能下载到沙盒里：

| 模型 | 体积 | 说明 |
|---|---|---|
| Qwen2.5 0.5B Q4_K_M | ~398 MB | 最小，老机型先跑通链路 |
| Llama 3.2 1B Q4_K_M | ~808 MB | 英文强、速度快 |
| Qwen2.5 1.5B Q4_K_M | ~986 MB | 中文与推理的平衡点 |
| Gemma 2 2B Q4_K_M | ~1.7 GB | 质量最好，8GB 内存起步 |

下载功能是**默认就有**的（进度、速度、取消、删除、占用统计都通）。

推理需要 llama.cpp 编进包里，默认关闭——因为要现场编译一个 xcframework，会拖慢流水线。开启方法见第 5 节。

---

## 2. 云打包（你没有 Mac，走这条）

### 一次性准备

1. 在 GitHub 建一个**空仓库**（Private 也可以，Actions 免费额度够用）
2. 把 `glasschat` 整个目录推上去：

```bash
cd glasschat
git init
git add .
git commit -m "init glasschat"
git branch -M main
git remote add origin https://github.com/<你的账号>/<仓库名>.git
git push -u origin main
```

> 注意：推的是 `glasschat` 目录里的内容，`project.yml` 要在仓库根目录。

### 每次出包

仓库页面 → **Actions** → 左侧 `build-ipa` → 右上 **Run workflow**：

| 参数 | 建议 |
|---|---|
| `runner` | `macos-26`（要液态玻璃和端侧模型就选这个）；如果报镜像不可用，换 `macos-15` |
| `with_apple_fm` | `true` |
| `with_llama` | 第一次先 `false`，等基础包能装上再考虑 |

跑完在 run 页面底部 **Artifacts** 下载 `GlassChat-ipa`，里面有：

- `GlassChat-unsigned.ipa` ← 侧载用这个
- `GlassChat.app.zip` ← 想在 Mac 上自己重签就用这个
- `build_primary.log` / `build_fallback.log` ← 编译日志

**自动降级**：两个新 API（`glassEffect` / FoundationModels）在不同 Xcode 版本上命名可能有差异。首次编译失败时，流水线会自动加上 `FALLBACK_BUILD LEGACY_GLASS` 再编一次——端侧模型入口隐藏、玻璃换成等效实现，其余功能全在，保证你一定拿到包（日志里有黄色 warning 提示走了降级）。

### 装到 iPhone 上

未签名 IPA 不能直接装，选一种：

1. **Sideloadly（Windows 可用，最省事）**
   打开 → 拖入 IPA → Apple ID 或你的 **企业 p12 + mobileprovision** → Start。免费 Apple ID 签 7 天，企业证书有效期看证书本身。
2. **AltStore / SideStore**：需要一台常开的电脑做 AltServer。
3. **TrollStore**：系统版本在支持范围内的话，直接拖进去永久签。
4. **你自己的企业证书**：`ios-enterprise-cert` 里的 p12 + mobileprovision 可以直接喂给 Sideloadly。

装之前确认手机的 **设置 → 通用 → VPN与设备管理** 里信任了对应证书。

---

## 3. 界面与交互

- **对话页**：玻璃气泡、流式打字光标、长按菜单（重命名 / 删除）、右下角悬浮新建按钮
- **对话内**：顶部胶囊切模型（随时从 DeepSeek 换到端侧模型，上下文保留）、`···` 里重答 / 复制全文 / 清空
- **模型页**：端侧卡、本地模型下载列表（进度条 + 实时速度）、服务商快捷设默认
- **设置页**：服务商增删改、默认模型、深浅色、存储统计

液态玻璃是**真 API**：iOS 26 上走 `.glassEffect()`，老系统自动退化成「超薄材质 + 描边 + 顶部高光」，视觉接近，代码零分支。见 `Sources/Design/GlassKit.swift`。

编译开关（都在 `SWIFT_ACTIVE_COMPILATION_CONDITIONS`）：

| 条件 | 作用 |
|---|---|
| `APPLE_FM` | 编译端侧模型后端（需 Xcode 26 SDK） |
| `LOCAL_LLAMA` | 编译 llama.cpp 推理（需 xcframework + 桥接头） |
| `LEGACY_GLASS` | 强制不用 `glassEffect`，走等效玻璃（降级构建用） |

---

## 4. 目录结构

```
glasschat/
├── project.yml                  XcodeGen 工程描述（改 BundleID / 版本号在这里）
├── Resources/
│   ├── Info.plist               ATS 放开、局域网权限说明
│   └── Assets.xcassets/         App 图标（脚本生成）、主题色
├── Sources/
│   ├── App/                     入口 + 根 TabView + 首次引导
│   ├── Design/                  液态玻璃组件、极光背景
│   ├── Models/                  ChatMessage / Conversation / ProviderProfile
│   ├── Storage/                 JSON 落盘、ChatStore（流式状态机）
│   ├── Networking/              OpenAI 协议 SSE 客户端 + 引擎工厂
│   ├── Local/                   端侧引擎、llama.cpp 引擎、模型清单与下载器
│   └── Features/                列表 / 对话 / 模型 / 设置 / 服务商编辑
├── Support/Llama-Bridging-Header.h   仅 LOCAL_LLAMA 构建使用
├── scripts/
│   ├── make_icon.py             生成 1024 图标
│   ├── package_ipa.sh           打未签名 IPA
│   └── selfcheck.py             括号 / 类型重复自检
└── .github/workflows/build-ipa.yml
```

---

## 5. 开启本地 GGUF 推理（可选）

触发 workflow 时把 `with_llama` 勾上。流水线会：

1. clone `ggml-org/llama.cpp`（默认最新 main）
2. 跑 `build-xcframework.sh` 编出 `build-apple/llama.xcframework`
3. 编译 App 时追加
   `-framework llama`、`FRAMEWORK_SEARCH_PATHS`、`SWIFT_OBJC_BRIDGING_HEADER`、`LOCAL_LLAMA`

对应代码在 `Sources/Local/LlamaEngine.swift`，默认整段被 `#if LOCAL_LLAMA` 裁掉。

几个已知坑，遇到了按这个改：

| 现象 | 处理 |
|---|---|
| 报 `cannot find 'Glass'` / `glassEffect` | 该 Xcode 还没有液态玻璃 API，用 `LEGACY_GLASS` 编（降级构建已自动这样做） |
| 报 FoundationModels 相关错 | 用 `APPLE_FM` 之外的条件编，端侧入口会自动隐藏 |
| `llama_load_model_from_file` 找不到 | 新版 llama.cpp 改名为 `llama_model_load_from_file`，同步改 Swift 调用 |
| 链接报 `_ggml_*` 未定义 | xcframework 是静态库时，把 `OTHER_LDFLAGS` 加 `-lc++ -framework Metal -framework MetalKit -framework Accelerate` |
| 一跑就闪退 | Metal 后端没链接上，或模型超过设备可用内存 |

想稳一点就把 llama.cpp pin 到一个具体 tag（把 workflow 里 `git clone --depth 1` 换成 `--branch bXXXX`）。

---

## 6. 想改什么，改哪里

| 需求 | 文件 |
|---|---|
| 改 App 名 / BundleID / 版本号 | `Resources/Info.plist`、`project.yml` |
| 加预置服务商 | `Sources/Models/ChatModels.swift` 的 `ProviderProfile.presets` |
| 加可下载模型 | `Sources/Local/LocalModelCatalog.swift` 的 `all` |
| 改系统提示词默认值 | `ProviderProfile.systemPrompt` / `SettingsStore.systemPrompt(for:)` |
| 改玻璃质感 | `Sources/Design/GlassKit.swift` |
| 改配色 | `Sources/Design/Theme.swift` |
| 换图标 | 改 `scripts/make_icon.py` 后重新生成，或直接替换 `icon-1024.png` |

---

## 7. 已知边界

- API Key 明文存在 App 沙盒的 `settings.json`（其他 App 读不到，但越狱设备上可读）。要更安全就换成 Keychain。
- 本地模型下载走 HuggingFace 直链，国内网络可能需要代理；下载失败会在列表里显示原因。
- 未签名包只是「没签名」，功能完整；签名失败是侧载工具/证书的问题，不是包的问题。
- 端侧模型的可用性依赖真机系统状态，模拟器上永远是「不可用」。
