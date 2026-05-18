import Foundation

enum HanimeError: LocalizedError {
    case cloudflareChallenge(URL)
    case ipBlocked
    case notFound
    case notLoggedIn
    case parseError(String)
    case httpError(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .cloudflareChallenge: "需要 Cloudflare 验证"
        case .ipBlocked: "IP 已被封锁"
        case .notFound: "页面不存在"
        case .notLoggedIn: "需要登录"
        case .parseError(let msg): "解析失败：\(msg)"
        case .httpError(let code, let msg): "HTTP 错误 \(code)：\(msg)"
        case .invalidResponse: "无效响应"
        }
    }
}
