import Foundation
import UIKit

/// 浏览器快速登录（OAuth 授权码模式）
/// 流程：App 唤起系统默认浏览器 → 用户在网页确认授权 → 浏览器 302 回跳 olkm-app://oauth/callback → App 用授权码换取令牌
@MainActor
final class QuickLoginService: ObservableObject {
    static let shared = QuickLoginService()

    /// 公众标识，可内置在 App 内
    private let publicClientId = "olkm_7404ee9478979bdf7f1a7699"
    private let authorizeEndpoint = "https://dcn1ow9br67n.doubaoapps.com/app/app_17kt59rsmc4/oauth/authorize"
    static let callbackURL = "olkm-app://oauth/callback"

    private let stateKey = "olkm.quicklogin.state"

    @Published var working = false
    @Published var errorText: String?

    private init() {}

    /// 唤起系统默认浏览器打开授权页
    func start() {
        errorText = nil
        let state = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        UserDefaults.standard.set(state, forKey: stateKey)

        var components = URLComponents(string: authorizeEndpoint)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: publicClientId),
            URLQueryItem(name: "redirect_uri", value: Self.callbackURL),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "all")
        ]

        guard let url = components?.url else {
            errorText = "无法生成授权地址"
            return
        }

        working = true
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor in
                self?.working = false
                self?.errorText = "无法打开系统浏览器，请稍后重试"
            }
        }
    }

    /// 处理浏览器回跳，成功返回令牌
    func complete(url: URL) async -> TokenBundle? {
        working = true
        defer { working = false }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            errorText = "回调地址无效"
            return nil
        }

        let items = components.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }

        let expected = UserDefaults.standard.string(forKey: stateKey) ?? ""
        let returned = value("state") ?? ""
        guard !expected.isEmpty, returned == expected else {
            errorText = "授权校验失败，请重新发起快速登录"
            return nil
        }
        UserDefaults.standard.removeObject(forKey: stateKey)

        if let denied = value("error"), !denied.isEmpty {
            errorText = denied == "access_denied" ? "你取消了授权" : "授权失败（\(denied)）"
            return nil
        }

        guard let code = value("code"), !code.isEmpty else {
            errorText = "没有拿到授权码，请重试"
            return nil
        }

        do {
            let bundle = try await APIClient.shared.post(
                "/api/client/oauth/exchange",
                body: ["code": code, "redirectUri": Self.callbackURL],
                as: TokenBundle.self,
                auth: false
            )
            errorText = nil
            return bundle
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? "换取登录状态失败，请重试"
            return nil
        }
    }

    func clearError() {
        errorText = nil
    }

    func reset() {
        working = false
        errorText = nil
    }
}
