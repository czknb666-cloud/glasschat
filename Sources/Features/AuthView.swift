import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 滑块人机验证（客户端）

struct SliderCaptcha: View {
    var onSolved: (Bool) -> Void

    @State private var dragX: CGFloat = 0
    @State private var released = false
    @State private var target: Double = SliderCaptcha.pickTarget()
    @State private var failFlash = false

    private let knob: CGFloat = 46
    private let trackHeight: CGFloat = 52
    private let tolerance = 0.07

    static func pickTarget() -> Double { Double.random(in: 0.25...0.75) }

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
                                onSolved(true)
                            } else {
                                Haptics.warning()
                                withAnimation(.easeInOut(duration: 0.06).repeatCount(3, autoreverses: true)) {
                                    failFlash = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                                    failFlash = false
                                    target = SliderCaptcha.pickTarget()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragX = 0 }
                                }
                                onSolved(false)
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
                        target = SliderCaptcha.pickTarget()
                        onSolved(false)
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
    @State private var verifyCode = ""
    @State private var serverDraft = ""
    @State private var humanPassed = false

    private var canSubmit: Bool {
        guard !auth.busy, humanPassed else { return false }
        guard !email.isEmpty, !password.isEmpty else { return false }
        if mode == .register {
            guard password == confirm else { return false }
            if auth.emailVerifyEnabled && verifyCode.isEmpty { return false }
        }
        return true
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
                            if auth.emailVerifyEnabled && mode == .register { verifyBlock }
                            captchaBlock
                        }
                        if let error = auth.error { notice(error, color: Palette.rose) }
                        if let info = auth.info { notice(info, color: Palette.mint) }
                        if !auth.isLoggedIn { submitButton }
                        if auth.isLoggedIn { logoutButton }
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
            await auth.loadSettings()
            if auth.isLoggedIn { await auth.refreshMe() }
        }
        .onChange(of: mode) { _, _ in
            humanPassed = false
            auth.error = nil
            auth.info = nil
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
            } else {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Palette.accent)
                Text(auth.siteName.map { "登录 \($0)" } ?? "登录到你的服务器")
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.top, 2)
                if let v = auth.serverVersion {
                    Text("服务端 v\(v)")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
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
                    Task { await auth.loadSettings() }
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
            if mode == .register && !auth.registrationEnabled {
                notice("服务端已关闭注册", color: Palette.amber)
            }
        }
    }

    private var verifyBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("邮箱验证码")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                TextField("6 位验证码", text: $verifyCode)
                    .font(.system(size: 14))
                    .keyboardType(.numberPad)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    Task { await auth.sendVerifyCode(email: email) }
                } label: {
                    Text(auth.cooldown > 0 ? "\(auth.cooldown)s" : (auth.sendingCode ? "发送中…" : "发送"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(auth.cooldown > 0 ? Color.secondary : Palette.accent)
                        .frame(width: 74)
                        .padding(.vertical, 11)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(auth.cooldown > 0 || auth.sendingCode)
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
                if humanPassed {
                    Text("已通过").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.mint)
                }
            }
            SliderCaptcha { ok in humanPassed = ok }
            if auth.captchaEnabled {
                Text("服务端已开启 Turnstile 人机验证，App 暂时无法代为通过，建议先用网页端登录后再回来。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.amber)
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

    private func submit() async {
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok: Bool
        switch mode {
        case .login:
            ok = await auth.login(email: mail, password: password)
        case .register:
            ok = await auth.register(email: mail, password: password,
                                     verifyCode: verifyCode.trimmingCharacters(in: .whitespaces))
        }
        if ok { dismiss() }
    }
}
