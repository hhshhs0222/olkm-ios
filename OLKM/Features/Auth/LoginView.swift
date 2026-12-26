import SwiftUI

enum AuthRoute: Hashable {
    case register
    case forgot
    case verifyLogin(pendingToken: String, maskedEmail: String, cooldown: Int)
    case verifyEmail(email: String, maskedEmail: String, cooldown: Int)
}

struct AuthFlowView: View {
    @State private var path: [AuthRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            LoginView(path: $path)
                .navigationDestination(for: AuthRoute.self) { route in
                    switch route {
                    case .register:
                        RegisterView(path: $path)
                    case .forgot:
                        ForgotPasswordView(path: $path)
                    case let .verifyLogin(pendingToken, maskedEmail, cooldown):
                        LoginVerifyView(path: $path, pendingToken: pendingToken, maskedEmail: maskedEmail, cooldown: cooldown)
                    case let .verifyEmail(email, maskedEmail, cooldown):
                        VerifyEmailView(path: $path, email: email, maskedEmail: maskedEmail, cooldown: cooldown)
                    }
                }
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var session: AppSession
    @ObservedObject private var quickLogin = QuickLoginService.shared
    @Binding var path: [AuthRoute]

    @State private var identifier = ""
    @State private var password = ""
    @State private var emailMode = false
    @State private var loading = false
    @State private var errorText: String?

    private var canSubmit: Bool {
        !identifier.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !loading
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                VStack(alignment: .leading, spacing: 10) {
                    Text(emailMode ? "邮箱" : "用户名 / 昵称")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textDim)

                    TextField(emailMode ? "请输入注册邮箱" : "请输入用户名或昵称", text: $identifier)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(emailMode ? .emailAddress : .default)
                        .fieldBox()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("密码")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textDim)

                    SecureField("请输入密码", text: $password)
                        .textContentType(.password)
                        .fieldBox()
                }

                if let errorText {
                    ErrorBanner(text: errorText)
                }

                Button {
                    Task { await submit() }
                } label: {
                    if loading {
                        ProgressView().tint(Theme.background)
                    } else {
                        Text("登录")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: canSubmit))
                .disabled(!canSubmit)

                if quickLogin.working {
                    HStack(spacing: 8) {
                        ProgressView().tint(Theme.primary)
                        Text("已打开浏览器，完成授权后会自动返回")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textDim)
                    }
                }

                if let quickError = quickLogin.errorText {
                    ErrorBanner(text: quickError)
                }

                HStack(spacing: 10) {
                    Rectangle().fill(Theme.border).frame(height: 1)
                    Text("或")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textDim)
                    Rectangle().fill(Theme.border).frame(height: 1)
                }

                Button {
                    quickLogin.start()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "safari")
                        Text("使用浏览器快速登录")
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(quickLogin.working)

                Text("用系统默认浏览器确认授权，自动返回并登录，权限覆盖账号全部功能")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textDim)

                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        toggleMode()
                    } label: {
                        Text(emailMode ? "忘记邮箱？改用昵称登录" : "忘记昵称？改用邮箱登录")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Theme.primary)
                    }

                    Button {
                        path.append(.forgot)
                    } label: {
                        Text("忘记密码？")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Theme.primary)
                    }
                }

                Divider().background(Theme.border)

                HStack(spacing: 6) {
                    Text("还没有账号？")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textDim)
                    Button {
                        path.append(.register)
                    } label: {
                        Text("注册")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.accent)
                    }
                }
            }
            .padding(24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("OLKM")
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundColor(Theme.primary)
            Text("登录你的 OLKM 账号")
                .font(.system(size: 14))
                .foregroundColor(Theme.textDim)
            Text("Moustache 工作室 · OLKM 团队")
                .font(.system(size: 12))
                .foregroundColor(Theme.textDim.opacity(0.8))
                .padding(.top, 2)
        }
        .padding(.top, 24)
        .padding(.bottom, 4)
    }

    private func toggleMode() {
        emailMode.toggle()
        identifier = ""
        errorText = nil
    }

    private func submit() async {
        errorText = nil
        let input = identifier.trimmingCharacters(in: .whitespaces)
        if input.isEmpty {
            errorText = emailMode ? "请输入注册邮箱" : "请输入用户名或昵称"
            return
        }
        if emailMode, !input.contains("@") {
            errorText = "请输入有效的邮箱地址"
            return
        }
        loading = true
        defer { loading = false }
        do {
            let result = try await APIClient.shared.post(
                "/api/client/auth/login",
                body: ["username": input, "password": password],
                as: LoginResult.self,
                auth: false
            )
            if result.requiresVerification, let pending = result.pendingToken {
                let masked = result.delivery?.maskedEmail ?? ""
                let cooldown = result.delivery?.cooldownSeconds ?? 60
                path.append(.verifyLogin(pendingToken: pending, maskedEmail: masked, cooldown: cooldown))
            } else if let access = result.accessToken, let refresh = result.refreshToken {
                let bundle = TokenBundle(
                    tokenType: result.tokenType,
                    accessToken: access,
                    expiresIn: result.expiresIn,
                    refreshToken: refresh,
                    refreshExpiresIn: result.refreshExpiresIn,
                    user: result.user
                )
                session.apply(tokens: bundle)
            } else {
                errorText = "登录响应异常，请重试"
            }
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? "登录失败，请重试"
        }
    }
}
