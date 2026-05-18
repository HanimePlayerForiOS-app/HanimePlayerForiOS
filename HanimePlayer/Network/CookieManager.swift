import Foundation
import WebKit

actor CookieManager {
    static let shared = CookieManager()

    private let defaults = UserDefaults.standard

    var isLoggedIn: Bool {
        defaults.bool(forKey: UDKey.isLoggedIn)
    }

    private var loginCookieString: String {
        defaults.string(forKey: UDKey.loginCookie) ?? ""
    }

    private var cloudflareCookieString: String {
        defaults.string(forKey: UDKey.cloudflareCookie) ?? ""
    }

    // Build the merged Cookie header for a request.
    func cookieHeader(for url: URL) -> String {
        var parts: [String] = []
        let login = loginCookieString.trimmingCharacters(in: .whitespaces)
        let cf = cloudflareCookieString.trimmingCharacters(in: .whitespaces)
        if !login.isEmpty { parts.append(login) }
        if !cf.isEmpty { parts.append(cf) }
        return parts.joined(separator: "; ")
    }

    // Save cookies captured from WKWebView. Authentication is confirmed separately.
    func saveLoginCookies(cookies: [HTTPCookie]) {
        let cookieString = cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
        guard !cookieString.isEmpty else { return }
        defaults.set(cookieString, forKey: UDKey.loginCookie)
    }

    // Save cookies from Set-Cookie response headers.
    func saveLoginCookies(from setCookieHeaders: [String]) {
        let cookiePairs = setCookieHeaders.compactMap { header -> String? in
            header.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespaces)
        }
        let merged = cookiePairs.joined(separator: "; ")
        defaults.set(merged, forKey: UDKey.loginCookie)
    }

    // Save Cloudflare cookies (from WKWebView interception).
    func saveCloudflareCookies(_ cookies: [HTTPCookie]) {
        let cfPairs = cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
        defaults.set(cfPairs, forKey: UDKey.cloudflareCookie)
    }

    func saveUserId(_ userId: String) {
        defaults.set(userId, forKey: UDKey.savedUserId)
    }

    func markLoggedIn(userId: String) {
        defaults.set(userId, forKey: UDKey.savedUserId)
        defaults.set(true, forKey: UDKey.isLoggedIn)
    }

    func clearLoginState() {
        defaults.removeObject(forKey: UDKey.loginCookie)
        defaults.removeObject(forKey: UDKey.isLoggedIn)
        defaults.removeObject(forKey: UDKey.savedUserId)
    }

    func savedUserId() -> String? {
        defaults.string(forKey: UDKey.savedUserId)
    }

    func clearAll() {
        defaults.removeObject(forKey: UDKey.loginCookie)
        defaults.removeObject(forKey: UDKey.cloudflareCookie)
        defaults.removeObject(forKey: UDKey.isLoggedIn)
        defaults.removeObject(forKey: UDKey.savedUserId)
    }

    func clearWebSessionData() async {
        await withCheckedContinuation { continuation in
            Task { @MainActor in
                let store = WKWebsiteDataStore.default()
                let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
                store.fetchDataRecords(ofTypes: dataTypes) { records in
                    let targets = records.filter { record in
                        let lower = record.displayName.lowercased()
                        return lower.contains("hanime") || lower.contains("javchu")
                    }
                    store.removeData(ofTypes: dataTypes, for: targets) {
                        continuation.resume()
                    }
                }
            }
        }
    }
}
