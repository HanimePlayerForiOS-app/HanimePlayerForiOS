import Foundation

// MARK: - Network

let hanimeURLs = [
    "https://hanime1.me/",
    "https://hanime1.com/",
    "https://hanimeone.me/",
]

var hanimeBaseURL: String {
    UserDefaults.standard.string(forKey: "base_url") ?? hanimeURLs[0]
}

let userAgent = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36"

// MARK: - UserDefaults Keys

enum UDKey {
    static let loginCookie = "cookie"
    static let cloudflareCookie = "cf_cookie"
    static let isLoggedIn = "is_already_login"
    static let savedUserId = "saved_user_id"
    static let baseURL = "base_url"
    static let csrfToken = "csrf_token"
}

// MARK: - Resolution

enum Resolution: String, CaseIterable {
    case p1080 = "1080P"
    case p720 = "720P"
    case p480 = "480P"
    case p240 = "240P"
    case unknown = "Unknown"

    static let orderedList: [Resolution] = [.p1080, .p720, .p480, .p240, .unknown]
}

// MARK: - Download

let downloadBackgroundSessionID = "com.hanimePlayer.download"
let downloadProgressInterval: TimeInterval = 0.5

// MARK: - Regex

let videoCodeRegex = /watch\?v=(\d+)/
let bannerVideoCodeRegex = /watch\?v=(\d+)/
