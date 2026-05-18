import Foundation

actor HanimeService {
    static let shared = HanimeService()

    private let client = HTTPClient.shared
    private var _csrfToken: String?
    var csrfToken: String? { _csrfToken }

    // MARK: - Home

    func getHomePage() async throws -> HomePage {
        let data = try await client.data(path: "")
        let html = String(data: data, encoding: .utf8) ?? ""
        let page = try HTMLParser.homePage(html)
        if let token = page.csrfToken { _csrfToken = token }
        if !page.userId.isEmpty {
            await CookieManager.shared.markLoggedIn(userId: page.userId)
        } else if await CookieManager.shared.isLoggedIn {
            await CookieManager.shared.clearLoginState()
        }
        return page
    }

    // MARK: - Search

    func search(filters: SearchFilters) async throws -> [HanimeInfo] {
        var components = URLComponents(string: hanimeBaseURL + "search")!
        components.queryItems = filters.toQueryItems()
        let urlString = components.url?.absoluteString ?? (hanimeBaseURL + "search")
        let data = try await client.data(path: urlString)
        let html = String(data: data, encoding: .utf8) ?? ""
        return try HTMLParser.searchResults(html)
    }

    // MARK: - Video

    func getVideo(code: String) async throws -> HanimeVideo {
        let data = try await client.data(path: "watch?v=\(code)")
        let html = String(data: data, encoding: .utf8) ?? ""
        let video = try HTMLParser.videoDetail(html)
        if let token = video.csrfToken { _csrfToken = token }
        return video
    }

    // MARK: - Login

    func fetchLoginCSRFToken() async throws -> String {
        let data = try await client.data(path: "login")
        let html = String(data: data, encoding: .utf8) ?? ""
        guard let token = HTMLParser.extractCSRFToken(from: html) else {
            throw HanimeError.parseError("CSRF token not found on login page")
        }
        _csrfToken = token
        return token
    }

    func login(email: String, password: String) async throws {
        let token = try await fetchLoginCSRFToken()
        let body = ["email": email, "password": password, "_token": token, "remember": "1"]
        let data = try await client.post(path: "login", formBody: body, csrfToken: token)
        // Verify login: GET /login should 404 when logged in
        if let verifyData = try? await client.data(path: "login") {
            let html = String(data: verifyData, encoding: .utf8) ?? ""
            if !html.contains("login") { return } // logged in
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        if html.contains("error") || html.contains("無效") {
            throw HanimeError.parseError("Login failed — check credentials")
        }
    }

    func verifyLogin() async throws -> String {
        do {
            let page = try await getHomePage()
            guard !page.userId.isEmpty else {
                await CookieManager.shared.clearLoginState()
                throw HanimeError.notLoggedIn
            }
            await CookieManager.shared.markLoggedIn(userId: page.userId)
            return page.userId
        } catch {
            if let hanimeError = error as? HanimeError,
               case .cloudflareChallenge = hanimeError {
                throw error
            }
            await CookieManager.shared.clearLoginState()
            throw error
        }
    }

    // MARK: - Comments

    func getComments(type: String, id: String) async throws -> VideoComments {
        let path = "loadComment?type=\(type)&id=\(id)"
        let data = try await client.data(path: path)
        let json = String(data: data, encoding: .utf8) ?? ""
        return try HTMLParser.comments(json)
    }

    func getCommentReplies(commentId: String) async throws -> VideoComments {
        let data = try await client.data(path: "loadReplies?id=\(commentId)")
        let json = String(data: data, encoding: .utf8) ?? ""
        return try HTMLParser.commentReplies(json)
    }

    func postComment(userId: String, targetId: String, type: String, text: String) async throws {
        let body: [String: String] = [
            "comment-user-id": userId,
            "comment-post-id": targetId,
            "comment-content": text,
            "_token": _csrfToken ?? "",
        ]
        _ = try await client.post(path: "createComment", formBody: body, csrfToken: _csrfToken)
    }

    func likeComment(foreignId: String, isPositive: Bool, likeUserId: String) async throws {
        let body: [String: String] = [
            "foreign_id": foreignId,
            "is_positive": isPositive ? "1" : "0",
            "like-user-id": likeUserId,
            "_token": _csrfToken ?? "",
        ]
        _ = try await client.post(path: "commentLike", formBody: body, csrfToken: _csrfToken)
    }

    // MARK: - My Lists

    func getMyListItems(userId: String, listType: MyListType, page: Int) async throws -> MyListItems<HanimeInfo> {
        let data = try await client.data(path: "user/\(userId)/\(listType.rawValue)?page=\(page)")
        let html = String(data: data, encoding: .utf8) ?? ""
        let result = try HTMLParser.myListItems(html)
        if let token = result.csrfToken { _csrfToken = token }
        return result
    }

    func getPlaylistItems(listCode: String, page: Int) async throws -> MyListItems<HanimeInfo> {
        let data = try await client.data(path: "playlist?list=\(listCode)&page=\(page)")
        let html = String(data: data, encoding: .utf8) ?? ""
        let result = try HTMLParser.playlistItems(html)
        if let token = result.csrfToken { _csrfToken = token }
        return result
    }

    func getPlaylists(userId: String, page: Int) async throws -> Playlists {
        let data = try await client.data(path: "user/\(userId)/playlists?page=\(page)")
        let html = String(data: data, encoding: .utf8) ?? ""
        let result = try HTMLParser.playlists(html)
        if let token = result.csrfToken { _csrfToken = token }
        return result
    }

    func toggleFavorite(videoCode: String, isFav: Bool, userId: String? = nil) async throws {
        let savedUserId = await CookieManager.shared.savedUserId()
        let currentUserId = userId ?? savedUserId
        guard let currentUserId, !currentUserId.isEmpty else {
            throw HanimeError.notLoggedIn
        }
        guard let token = _csrfToken, !token.isEmpty else {
            _ = try await getVideo(code: videoCode)
            guard let token = _csrfToken, !token.isEmpty else {
                throw HanimeError.parseError("CSRF token not found")
            }
            return try await toggleFavorite(videoCode: videoCode, isFav: isFav, userId: currentUserId)
        }
        // Matches Android HanimeMyListService.addToMyFavVideo:
        //   like-status: "" to add a favorite, "1" to cancel an existing one.
        let body: [String: String] = [
            "like-foreign-id": videoCode,
            "like-status": isFav ? "1" : "",
            "_token": token,
            "like-user-id": currentUserId,
            "like-is-positive": "1",
        ]
        _ = try await client.post(path: "like", formBody: body, csrfToken: token)
    }

    func addToPlaylist(listCode: String, videoCode: String, isChecked: Bool) async throws {
        guard let token = _csrfToken, !token.isEmpty else {
            _ = try await getVideo(code: videoCode)
            return try await addToPlaylist(listCode: listCode, videoCode: videoCode, isChecked: isChecked)
        }
        let body: [String: String] = [
            "_token": token,
            "input_id": listCode,
            "video_id": videoCode,
            "is_checked": isChecked ? "true" : "false",
            "user_id": await CookieManager.shared.savedUserId() ?? "",
        ]
        _ = try await client.post(path: "save", formBody: body, csrfToken: token)
    }

    func deleteFromMyList(playlistId: String, videoCode: String) async throws {
        // Matches Android HanimeMyListService.deleteMyListItems. `playlist_id`
        // is the list slot — `likes`/`saves` for built-in lists, or the custom
        // playlist's listCode for user-created playlists.
        let body: [String: String] = [
            "playlist_id": playlistId,
            "video_id": videoCode,
            "count": "1",
            "_token": _csrfToken ?? "",
        ]
        _ = try await client.post(path: "deletePlayitem", formBody: body, csrfToken: _csrfToken)
    }

    func createPlaylist(videoCode: String, title: String, desc: String = "") async throws {
        guard let token = _csrfToken, !token.isEmpty else {
            if !videoCode.isEmpty {
                _ = try await getVideo(code: videoCode)
            } else if let userId = await CookieManager.shared.savedUserId(), !userId.isEmpty {
                _ = try await getPlaylists(userId: userId, page: 1)
            }
            return try await createPlaylist(videoCode: videoCode, title: title, desc: desc)
        }
        let body: [String: String] = [
            "_token": token,
            "create-playlist-video-id": videoCode,
            "playlist-title": title,
            "playlist-description": desc,
        ]
        _ = try await client.post(path: "createPlaylist", formBody: body, csrfToken: token)
    }

    // MARK: - Subscriptions

    func getSubscriptions(page: Int) async throws -> MySubscriptions {
        let data = try await client.data(path: "subscriptions?page=\(page)")
        let html = String(data: data, encoding: .utf8) ?? ""
        return try HTMLParser.subscriptions(html)
    }

    func toggleSubscription(userId: String, artistId: String, isSubscribed: Bool) async throws {
        guard let token = _csrfToken, !token.isEmpty else {
            _ = try await getHomePage()
            guard _csrfToken != nil else {
                throw HanimeError.parseError("CSRF token not found")
            }
            return try await toggleSubscription(userId: userId, artistId: artistId, isSubscribed: isSubscribed)
        }
        let body: [String: String] = [
            "subscribe-user-id": userId,
            "subscribe-artist-id": artistId,
            // Match Android behavior:
            // not subscribed -> "" (subscribe), subscribed -> "1" (unsubscribe)
            "subscribe-status": isSubscribed ? "1" : "",
            "_token": token,
        ]
        _ = try await client.post(path: "subscribe", formBody: body, csrfToken: token)
    }
}
