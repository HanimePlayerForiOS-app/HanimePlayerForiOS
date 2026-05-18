import SwiftUI
import WebKit

struct CookieWebView: UIViewRepresentable {
    let url: URL
    /// Fires whenever the WebView cookie store changes. Use this to capture
    /// Cloudflare cookies eagerly during browsing. Fire-and-forget.
    var onCookiesChanged: (([HTTPCookie]) -> Void)? = nil
    /// Fires once when the WebView navigates away from `/login` to a hanime host
    /// (mirrors Android `shouldOverrideUrlLoading` with `isRedirect && isSameUrl`).
    /// The callback should save cookies and verify the session. Returning `true`
    /// closes the WebView; `false` keeps it open so the user can retry.
    var onLoginDetected: (([HTTPCookie]) async -> Bool)? = nil
    var clearWebsiteDataOnDisappear: Bool = false

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = userAgent
        webView.navigationDelegate = context.coordinator
        config.websiteDataStore.httpCookieStore.add(context.coordinator)

        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.configuration.websiteDataStore.httpCookieStore.remove(coordinator)
        guard coordinator.parent.clearWebsiteDataOnDisappear else { return }

        let store = WKWebsiteDataStore.default()
        let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        store.fetchDataRecords(ofTypes: dataTypes) { records in
            let targets = records.filter { record in
                let lower = record.displayName.lowercased()
                return lower.contains("hanime") || lower.contains("javchu")
            }
            store.removeData(ofTypes: dataTypes, for: targets) { }
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        var parent: CookieWebView
        private var wasOnLoginPage = false
        private var isVerifying = false
        private var didCompleteLogin = false

        init(parent: CookieWebView) {
            self.parent = parent
        }

        // MARK: - Cookie store observer

        nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            cookieStore.getAllCookies { cookies in
                Task { @MainActor [weak self] in
                    self?.parent.onCookiesChanged?(cookies)
                }
            }
        }

        // MARK: - Navigation delegate

        // Detect server redirects out of /login on a hanime host, matching the
        // Android client's intercept in shouldOverrideUrlLoading.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(.allow)
            guard !didCompleteLogin, !isVerifying else { return }
            guard let target = navigationAction.request.url else { return }
            guard isHanimeHost(target.host) else { return }

            // Server redirects after form submission show up here as navigationType .other.
            let isRedirectLike = navigationAction.navigationType == .other
            let leavingLogin = wasOnLoginPage && !target.path.hasPrefix("/login")
            guard isRedirectLike, leavingLogin else { return }
            attemptVerify(webView: webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let url = webView.url else { return }
            if url.path.hasPrefix("/login") {
                wasOnLoginPage = true
                return
            }
            // Fallback path: if decidePolicy didn't trigger (e.g. JS-driven navigation),
            // catch the post-login page load here.
            guard !didCompleteLogin, !isVerifying, wasOnLoginPage else { return }
            guard isHanimeHost(url.host) else { return }
            attemptVerify(webView: webView)
        }

        // MARK: - Verification

        private func attemptVerify(webView: WKWebView) {
            isVerifying = true
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let succeeded = await (self.parent.onLoginDetected?(cookies)) ?? false
                    if succeeded {
                        self.didCompleteLogin = true
                    } else {
                        // Allow re-detection on the next navigation.
                        self.isVerifying = false
                        self.wasOnLoginPage = false
                    }
                }
            }
        }

        private func isHanimeHost(_ host: String?) -> Bool {
            guard let host else { return false }
            return host.contains("hanime") || host.contains("javchu")
        }
    }
}
