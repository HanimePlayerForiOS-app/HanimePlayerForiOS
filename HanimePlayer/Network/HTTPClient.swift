import Foundation

actor HTTPClient {
    static let shared = HTTPClient()

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    // Video/download requests use this (no cookies, same UA).
    static let mediaSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config)
    }()

    // Perform an HTTP GET request, returns raw Data.
    func data(path: String, extraHeaders: [String: String] = [:]) async throws -> Data {
        let url = try buildURL(path: path)
        var request = URLRequest(url: url)
        try await applyHeaders(to: &request, extraHeaders: extraHeaders)
        return try await execute(request)
    }

    // Perform an HTTP POST with a form body.
    func post(
        path: String,
        formBody: [String: String],
        csrfToken: String? = nil,
        extraHeaders: [String: String] = [:]
    ) async throws -> Data {
        let url = try buildURL(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if let token = csrfToken {
            request.setValue(token, forHTTPHeaderField: "X-CSRF-TOKEN")
        }
        request.httpBody = formBody.toFormEncoded()
        try await applyHeaders(to: &request, extraHeaders: extraHeaders)
        return try await execute(request)
    }

    private func buildURL(path: String) throws -> URL {
        if path.hasPrefix("http") {
            guard let url = URL(string: path) else { throw HanimeError.invalidResponse }
            return url
        }
        guard let url = URL(string: hanimeBaseURL + path) else { throw HanimeError.invalidResponse }
        return url
    }

    private func applyHeaders(to request: inout URLRequest, extraHeaders: [String: String]) async throws {
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let cookie = await CookieManager.shared.cookieHeader(for: request.url!)
        if !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        for (key, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
    }

    private func execute(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HanimeError.invalidResponse }

        switch http.statusCode {
        case 200...299:
            return data
        case 403:
            // Cloudflare challenge detection
            if http.value(forHTTPHeaderField: "cf-mitigated") == "challenge" {
                throw HanimeError.cloudflareChallenge(request.url!)
            }
            let body = String(data: data, encoding: .utf8) ?? ""
            if body.contains("Just a moment") || body.contains("cf-browser-verification") {
                throw HanimeError.cloudflareChallenge(request.url!)
            }
            if body.contains("you have been blocked") || body.contains("IP") {
                throw HanimeError.ipBlocked
            }
            throw HanimeError.httpError(403, body)
        case 404, 500:
            throw HanimeError.notFound
        default:
            throw HanimeError.httpError(http.statusCode, HTTPURLResponse.localizedString(forStatusCode: http.statusCode))
        }
    }
}

private extension Dictionary where Key == String, Value == String {
    func toFormEncoded() -> Data? {
        map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? v
            return "\(ek)=\(ev)"
        }
        .joined(separator: "&")
        .data(using: .utf8)
    }
}
