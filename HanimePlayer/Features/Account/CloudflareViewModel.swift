import SwiftUI

@MainActor
@Observable
final class CloudflareViewModel {
    var isPresentingChallenge = false
    var challengeURL: URL?
    private var continuation: CheckedContinuation<Void, Never>?

    func triggerChallenge(for url: URL) async {
        challengeURL = url
        isPresentingChallenge = true
        await withCheckedContinuation { cont in
            continuation = cont
        }
    }

    func resolve(cookies: [HTTPCookie]) async {
        await CookieManager.shared.saveCloudflareCookies(cookies)
        isPresentingChallenge = false
        challengeURL = nil
        continuation?.resume()
        continuation = nil
        NotificationCenter.default.post(name: .cloudflareResolved, object: nil)
    }
}
