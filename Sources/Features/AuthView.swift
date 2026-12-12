import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 滑块人机验证（服务端签发目标位置）

struct SliderCaptcha: View {
    let target: Double
    let tolerance: Double
    var onSolved: (Double) -> Void
    var onFail: () -> Void
    var onRefresh: () -> Void

    @State private var dragX: CGFloat = 0
    @State private var released = false
    @State private var failFlash = false

    private let knob: CGFloat = 46
    private let trackHeight: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            let usable = max(1, geo.size.width - knob - 8)
            let holeX = CGFloat(target) * usable + 4

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))

                Circle()
                    .fill(Palette.accent.opacity(failFlash ? 0.55 : 0.26))
                    .overlay(Circle().strokeBorder(Palette.accent.opacity(0.85), lineWidth: 1.5))
                    .frame(width: knob, height: knob)
                    .offset(x: holeX)

                if dragX < 8 && !released {
                    Text("按住滑块，拖到圆圈")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.leading, knob + 20)
                }

                ZStack {
                    Circle().fill(released ? Palette.mint : Palette.accent)
                    Image(systemName: released ? "checkmark" : "chevron.right.2")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: knob, height: knob)
                .offset(x: dragX)
                .gesture(
                    DragGesture()
                        .onChanged { v in
                            guard !released else { return }
                            dragX = min(max(0, v.translation.width), usable)
                        }
                        .onEnded { _ in
                            guard !released else { return }
                            let value = Double(dragX / usable)
                            if abs(value - target) <= tolerance {
                                released = true
                                Haptics.success()
                                onSolved(value)
                            } else {
                                Haptics.warning()
                                withAnimation(.easeInOut(duration: 0.06).repeatCount(3, autoreverses: true)) {
                                    failFlash = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                                    failFlash = false
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragX = 0 }
                                }
                                onFail()
                            }
                        }
                )
            }
            .frame(height: trackHeight)
            .clipShape(RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: trackHeight / 2, style: .continuous)
                    .strokeBorder(Palette.separator.opacity(0.6), lineWidth: 0.5)
            )
            .overlay(alignment: .trailing) {
                if released {
                    Button {
                        released = false
                        dragX = 0
                        onRefresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.trailing, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: trackHeight)
    }
}

// MARK: - 登录 / 注册

struct AuthView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var auth = AuthStore.shared

    enum Mode: String, CaseIterable, Identifiable {
        case login = "登录"
        case register = "注册"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .login
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var serverDraft = ""
    @State private var challenge: CaptchaChallenge?
    @State private var solvedOffset: Double?

    private var canSubmit: Bool {
        !email.isEmpty && !password.isEmpty
            && (mode == .login || password == confirm)
            && solvedOffset != nil && challenge != nil
            && !auth.busy
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 16) {
                        header

                        if !auth.isLoggedIn {
                            serverBlock
                            formBlock
                            captchaBlock
                        }

                        if let error = auth.error { notice(error, color: Palette.rose) }
                        if let info = auth.info { notice(info, color: Palette.mint) }

                        if auth.isLoggedIn { logoutButton } else { submitButton }
                        Spacer(minLength: 20)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(auth.isLoggedIn ? "账号" : "登录 / 注册")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task {
            serverDraft = auth.serverURL
            if auth.isLoggedIn {
                await auth.refreshMe()
            } else {
                await refreshCaptcha()
            }
        }
        .onChange(of: mode) { _, _ in
            solvedOffset = nil
            Task { await refreshCaptcha() }
        }
    }

    // MARK: 子视图

    private var header: some View {
        VStack(spacing: 6) {
            if let user = auth.user {
                ZStack {
                    Circle().fill(Palette.accent.opacity(0.16))
                    Image(systemName: "person.fill")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Palette.accent)
                }
                .frame(width: 54, height: 54)
                Text(user.username ?? user.email)
                    .font(.system(size: 15, weight: .semibold))
                Text(user.email)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("已登录")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.mint)
            } else {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Palette.accent)
                Text(mode == .login ? "登录到光语账号" : "创建光语账号")
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.top, 2)
                HStack(spacing: 6) {
                    Circle()
                        .fill(auth.online == false ? Palette.rose : (auth.online == true ? Palette.mint : Palette.amber))
                        .frame(width: 6, height: 6)
                    Text(auth.online == false ? "服务器未连通" : (auth.online == true ? "服务器正常" : "检测中…"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var serverBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("服务器地址")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                TextField(ServerAPI.defaultBase, text: $serverDraft)
                    .font(.system(size: 14))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button {
                    auth.serverURL = serverDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    solvedOffset = nil
                    Task {
                        await auth.ping()
                        await refreshCaptcha()
                    }
                } label: {
                    Text("保存")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var formBlock: some View {
        VStack(spacing: 10) {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases) { m in Text(m.rawValue).tag(m) }
            }
            .pickerStyle(.segmented)

            field("邮箱", text: $email, keyboard: .emailAddress, secure: false)
            field("密码", text: $password, keyboard: .default, secure: true)
            if mode == .register {
                field("确认密码", text: $confirm, keyboard: .default, secure: true)
            }
        }
    }

    private func field(_ title: String, text: Binding<String>, keyboard: UIKeyboardType, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Group {
                if secure {
                    SecureField(title, text: text)
                } else {
                    TextField(title, text: text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .font(.system(size: 14))
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var captchaBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("人机验证")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if solvedOffset != nil {
                    Text("已通过").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.mint)
                } else if auth.loadingCaptcha {
                    Text("加载中…").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
            }

            if let challenge {
                SliderCaptcha(
                    target: challenge.target,
                    tolerance: challenge.tolerance,
                    onSolved: { offset in solvedOffset = offset },
                    onFail: { solvedOffset = nil },
                    onRefresh: {
                        solvedOffset = nil
                        Task { await refreshCaptcha() }
                    }
                )
            } else {
                Button {
                    Task { await refreshCaptcha() }
                } label: {
                    Text(auth.loadingCaptcha ? "加载中…" : "获取验证码")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var submitButton: some View {
        Button {
            Task { await submit() }
        } label: {
            HStack(spacing: 8) {
                if auth.busy { ProgressView().controlSize(.small) }
                Text(mode == .login ? "登录" : "注册")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(canSubmit ? Palette.accent : Color(uiColor: .tertiarySystemFill),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
    }

    private var logoutButton: some View {
        Button(role: .destructive) {
            auth.logout()
            dismiss()
        } label: {
            Text("退出登录")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.rose)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Palette.rose.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func notice(_ text: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: 动作

    private func refreshCaptcha() async {
        solvedOffset = nil
        challenge = await auth.loadCaptcha()
    }

    private func submit() async {
        guard let challenge, let offset = solvedOffset else { return }
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok: Bool
        switch mode {
        case .login:
            ok = await auth.login(email: mail, password: password, captcha: challenge, offset: offset)
        case .register:
            ok = await auth.register(email: mail, password: password, captcha: challenge, offset: offset)
        }
        if ok {
            dismiss()
        } else {
            await refreshCaptcha()
        }
    }
}
