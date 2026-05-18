import SwiftUI

struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showWebView = false
    @State private var isVerifying = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.tint)

            Text("登录 HanimePlayer")
                .font(.title.bold())

            Text("通过网页登录，安全可靠")
                .foregroundStyle(.secondary)

            Text("请耐心等待，登录成功后网页会自动关闭")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if isVerifying {
                ProgressView("正在验证登录状态")
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Button {
                errorMessage = nil
                showWebView = true
            } label: {
                Text("打开登录页面")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showWebView) {
            loginWebView
        }
    }

    private var loginWebView: some View {
        NavigationStack {
            if let url = URL(string: hanimeBaseURL + "login") {
                CookieWebView(
                    url: url,
                    onCookiesChanged: { cookies in
                        let cfCookies = cookies.filter { $0.name == "cf_clearance" }
                        guard !cfCookies.isEmpty else { return }
                        Task { await CookieManager.shared.saveCloudflareCookies(cfCookies) }
                    },
                    onLoginDetected: { cookies in
                        await handleLoginCookies(cookies)
                    },
                    clearWebsiteDataOnDisappear: false
                )
                .ignoresSafeArea()
                .navigationTitle("登录")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showWebView = false }
                    }
                }
            }
        }
    }

    @MainActor
    private func handleLoginCookies(_ cookies: [HTTPCookie]) async -> Bool {
        guard !isVerifying else { return false }
        isVerifying = true
        defer { isVerifying = false }

        let hanimeCookies = cookies.filter {
            $0.domain.contains("hanime") || $0.domain.contains("javchu")
        }
        let cfCookies = hanimeCookies.filter { $0.name == "cf_clearance" }
        let loginCookies = hanimeCookies.filter { $0.name != "cf_clearance" }
        guard !loginCookies.isEmpty else { return false }

        // Persist BOTH cookie sets before verifying so HTTPClient sees them on the GET.
        if !cfCookies.isEmpty {
            await CookieManager.shared.saveCloudflareCookies(cfCookies)
        }
        await CookieManager.shared.saveLoginCookies(cookies: loginCookies)

        do {	
            _ = try await HanimeService.shared.verifyLogin()
            errorMessage = nil
            showWebView = false
            NotificationCenter.default.post(name: .loginSuccess, object: nil)
            return true
        } catch HanimeError.notLoggedIn {
            // Cookies present but home page returned anonymous — server hasn't
            // committed the session yet, or this fired on a pre-auth navigation.
            // Leave cookies in place so a retry can succeed without re-fetching CSRF.
            return false
        } catch {
            await CookieManager.shared.clearLoginState()
            errorMessage = error.localizedDescription
            return false
        }
    }
}
