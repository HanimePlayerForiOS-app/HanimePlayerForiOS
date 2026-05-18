import Foundation
import SwiftSoup

enum HTMLParser {

    private static let base = "https://hanime1.me/"

    // MARK: - CSRF Token

    static func extractCSRFToken(from html: String) -> String? {
        guard let body = try? SwiftSoup.parse(html, base).body() else { return nil }
        return try? body.select("input[name=_token]").first()?.attr("value")
    }

    // MARK: - Home Page

    static func homePage(_ html: String) throws -> HomePage {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")

        // User info
        let userInfo = try? body.select("div[id=user-modal-dp-wrapper]").first()
        let avatarUrl = try? userInfo?.select("img").first()?.absUrl("src")
        let username = try? userInfo?.getElementById("user-modal-name")?.text()
        let userHomeLink = (try? body.getElementById("user-modal-trigger")?.attr("href")) ?? ""
        let userId = userHomeLink.firstMatch(of: /\/user\/(\d+)/).map { String($0.1) } ?? ""

        // Banner
        let bannerCSS = try? body.select("div[id=home-banner-wrapper]").first()
        let bannerImg = try? bannerCSS?.previousElementSibling()
        let bannerTitle = try? bannerImg?.select("img").first()?.attr("alt")
        let bannerPic: String? = {
            guard let imgs = try? bannerImg?.select("img"), imgs.count > 0 else { return nil }
            return (try? imgs[safe: 1]?.absUrl("src")) ?? (try? imgs[0].absUrl("src"))
        }()
        let bannerDesc = try? bannerCSS?.select("h4").first()?.ownText()

        // Banner video code from <script> tags
        var bannerVideoCode: String? = nil
        let scripts = try body.select("script")
        for script in scripts {
            let data = try script.data()
            if data.contains("watch?v="),
               let match = data.firstMatch(of: /watch\?v=(\d+)/) {
                bannerVideoCode = String(match.1)
                break
            }
        }

        let banner: HomePage.Banner? = {
            guard let t = bannerTitle, let p = bannerPic else { return nil }
            return HomePage.Banner(title: t, description: bannerDesc, picUrl: p, videoCode: bannerVideoCode)
        }()

        // Home rows
        let rows = try body.select("div[id=home-rows-wrapper] > div")

        func extract(_ index: Int) -> [HanimeInfo] {
            guard let el = rows[safe: index] else { return [] }
            return extractHanimeInfo(from: el)
        }

        // Trailer row (index 12) uses simplified item layout
        let trailerEl = rows[safe: 12]
        let newAnimeTrailer: [HanimeInfo] = {
            guard let el = trailerEl else { return [] }
            guard let links = try? el.select("a"), !links.isEmpty() else {
                return extractHanimeInfo(from: el)
            }
            return links.compactMap { link -> HanimeInfo? in
                guard let videoCode = (try? link.attr("href"))?.toVideoCode() else { return nil }
                let coverUrl = (try? link.select("img").first()?.attr("src")) ?? ""
                let title = (try? link.select("div.home-rows-videos-title").first()?.text()) ?? ""
                guard !title.isEmpty && !coverUrl.isEmpty else { return nil }
                return HanimeInfo(title: title, coverUrl: coverUrl, videoCode: videoCode, itemType: .simplified)
            }
        }()

        return HomePage(
            csrfToken: csrfToken,
            avatarUrl: avatarUrl,
            username: username,
            userId: userId,
            banner: banner,
            latestHanime: extract(1),
            latestRelease: extract(0),
            ecchiAnime: extract(2),
            shortEpisodeAnime: extract(3),
            twoPointFiveDAnime: extract(7),
            threeDCG: extract(6),
            motionAnime: extract(5),
            twoDAnime: extract(8),
            aiGenerated: extract(10),
            mmd: extract(11),
            cosplay: extract(12),
            watchingNow: extract(13),
            newAnimeTrailer: newAnimeTrailer
        )
    }

    // MARK: - Individual Card

    static func extractHanimeInfo(from element: Element, selector: String = "div[class^=horizontal-card]") -> [HanimeInfo] {
        let items = (try? element.select(selector)) ?? Elements()
        return items.compactMap { hanimeNormalItem($0) }
    }

    private static func hanimeNormalItem(_ el: Element) -> HanimeInfo? {
        guard
            let title = try? el.select("div.title, h4.video-title").first()?.text().trimmingCharacters(in: .whitespaces),
            let coverUrl = try? el.select("img").first()?.absUrl("src"),
            let videoCode = el.videoCodeFromWatchLink(),
            !title.isEmpty, !coverUrl.isEmpty, !videoCode.isEmpty
        else { return nil }

        let thumbContainer = try? el.select("div[class^=thumb-container]")
        let duration = try? thumbContainer?.select("div[class^=duration]").first()?.text()
        let views = try? thumbContainer?.select("div[class^=stat-item]")[safe: 1]?.text()

        let artistUploadText = (try? el.select("div.subtitle a, div.video-meta-data a").first()?.text().trimmingCharacters(in: .whitespaces)) ?? ""
        var artist = ""
        var uploadTime = ""
        if artistUploadText.contains("•") {
            let parts = artistUploadText.split(separator: "•").map { $0.trimmingCharacters(in: .whitespaces) }
            artist = parts[safe: 0] ?? ""
            uploadTime = parts[safe: 1] ?? ""
        }
        let reviewsFull = (try? el.select(".stats-container .stat-item").first()?.text()) ?? ""
        let reviews = reviewsFull.replacingOccurrences(of: "thumb_up", with: "").trimmingCharacters(in: .whitespaces)

        return HanimeInfo(
            title: title, coverUrl: coverUrl, videoCode: videoCode,
            duration: duration, views: views, uploadTime: uploadTime,
            itemType: .normal, reviews: reviews, currentArtist: artist
        )
    }

    private static func hanimeSimplifiedItem(_ el: Element) -> HanimeInfo? {
        guard
            let videoCode = (try? el.attr("href"))?.toVideoCode(),
            let coverUrl = try? el.select("img").first()?.attr("src"),
            let title = try? el.select("div[class=home-rows-videos-title]").first()?.text(),
            !videoCode.isEmpty, !coverUrl.isEmpty, !title.isEmpty
        else { return nil }
        return HanimeInfo(title: title, coverUrl: coverUrl, videoCode: videoCode, itemType: .simplified)
    }

    // MARK: - Search

    static func searchResults(_ html: String) throws -> [HanimeInfo] {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        if let normal = try? body.getElementsByClass("content-padding-new").first() {
            let items = (try? normal.select("div[class^=horizontal-card]")) ?? Elements()
            return items.compactMap { hanimeNormalItem($0) }
        } else if let simplified = try? body.getElementsByClass("home-rows-videos-wrapper").first() {
            let items = try simplified.children()
            return items.compactMap { hanimeSimplifiedItem($0) }
        }
        return []
    }

    // MARK: - Video Detail

    static func videoDetail(_ html: String) throws -> HanimeVideo {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")
        let currentUserId = try? body.select("input[name=like-user-id]").first()?.attr("value")

        guard let title = try body.getElementById("shareBtn-title")?.text(), !title.isEmpty else {
            throw HanimeError.parseError("title not found")
        }

        // Like status
        let likeStatusRaw = try? body.select("[name=like-status]").first()?.attr("value")
        let isFav = !(likeStatusRaw?.isEmpty ?? true)
        let favTimes = (try? body.select("input[name=likes-count]").first()?.attr("value")).flatMap { Int($0) }

        // Descriptions
        let detailWrapper = try? body.select("div[class=video-details-wrapper]").first()
        let captionText = try? detailWrapper?.select("div[class^=video-caption-text]").first()
        let chineseTitle = try? captionText?.previousElementSibling()?.ownText()
        let introduction = try? captionText?.ownText()

        // Upload time / views
        let metaText = try? detailWrapper?.select("div > div > div").first()?.text()
        let viewsUploadRegex = /(觀看次數|观看次数)：(.+)次 *(\d{4}-\d{2}-\d{2})/
        var uploadTime: String? = nil
        var views: String? = nil
        if let meta = metaText, let match = meta.firstMatch(of: viewsUploadRegex) {
            views = String(match.2)
            uploadTime = String(match.3)
        }

        // Tags
        let tagElements = try body.getElementsByClass("single-video-tag")
        let tags: [HanimeVideo.Tag] = tagElements.compactMap { tag -> HanimeVideo.Tag? in
            guard let child = try? tag.child(0), (try? child.hasAttr("href")) == true else { return nil }
            let text = ((try? child.text()) ?? "")
                .components(separatedBy: " (").first?
                .drop(while: { $0 == Character("#") })
                .trimmingCharacters(in: .whitespaces) ?? ""
            let href = (try? child.absUrl("href")) ?? (try? child.attr("href")) ?? ""
            let queryItems = URLComponents(string: href)?.queryItems ?? []
            let parsedQuery = queryItems
                .first { $0.name == "query" }?
                .value?
                .trimmingCharacters(in: .whitespaces)
            let parsedSearchKey = queryItems
                .first { $0.name == "tags[]" }?
                .value?
                .trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            let query = parsedQuery?.isEmpty == false ? parsedQuery : nil
            let searchKey = parsedSearchKey?.isEmpty == false ? parsedSearchKey : nil
            if query == nil && searchKey == nil {
                return HanimeVideo.Tag(name: text, query: text, searchKey: nil)
            }
            return HanimeVideo.Tag(name: text, query: query, searchKey: searchKey)
        }

        // My playlists
        let playlistCheckboxes = try body.select("div[class~=playlist-checkbox-wrapper]")
        let myListInfo: [HanimeVideo.MyList.MyListInfo] = playlistCheckboxes.compactMap { item in
            guard
                let title = try? item.select("span").first()?.ownText(),
                let input = try? item.select("input").first(),
                let code = try? input.attr("id"),
                !code.isEmpty
            else { return nil }
            let selected = (try? input.hasAttr("checked")) == true
            return HanimeVideo.MyList.MyListInfo(code: code, title: title, isSelected: selected)
        }
        let isWatchLater = (try? body.getElementById("playlist-save-checkbox")?.select("input").first()?.hasAttr("checked")) == true
        let myList = HanimeVideo.MyList(isWatchLater: isWatchLater, myListInfo: myListInfo)

        // Series playlist
        let playlistWrapper = try? body.select("div[id=video-playlist-wrapper]").first()
        let playlist: HanimeVideo.Playlist? = playlistWrapper.flatMap { wrapper -> HanimeVideo.Playlist? in
            let playlistName = try? wrapper.select("div > div > h4").first()?.text()
            let scroll = try? wrapper.getElementById("playlist-scroll")
            let videoList: [HanimeInfo] = scroll?.children().compactMap { parent -> HanimeInfo? in
                guard (try? parent.tagName()) != "a" else { return nil }
                let videoCode = (try? parent.select("div > a").first()?.absUrl("href"))?.toVideoCode() ?? ""
                guard !videoCode.isEmpty else { return nil }
                let panel = try? parent.select("div[class^=card-mobile-panel]").first()
                let img = try? panel?.select("div > div > div > img")[safe: 1]
                let isPlaying = (try? panel?.select("div > div > div > div").first()?.text().contains("播放")) == true
                let durationEls = try? panel?.select("div[class*=card-mobile-duration]")
                let duration = try? durationEls?.first()?.text()
                let views = try? durationEls?[safe: 2]?.text().components(separatedBy: "次").first
                let coverUrl = (try? img?.absUrl("src")) ?? ""
                let title = (try? img?.attr("alt")) ?? ""
                guard !coverUrl.isEmpty && !title.isEmpty else { return nil }
                return HanimeInfo(title: title, coverUrl: coverUrl, videoCode: videoCode, duration: duration, views: views, isPlaying: isPlaying, itemType: .normal)
            } ?? []
            return HanimeVideo.Playlist(playlistName: playlistName, videos: videoList)
        }

        // Related anime
        let relatedContent = try? body.getElementById("related-tabcontent")
        var relatedAnimes: [HanimeInfo] = []
        if let related = relatedContent {
            let firstChild = try? related.child(0)
            let children = try? firstChild?.children()
            let isSimplified = (try? children?.first()?.select("a").first()?.getElementsByClass("home-rows-videos-div").first()) != nil
            if isSimplified {
                for child in children ?? Elements() {
                    guard let link = try? child.select("a").first(),
                          let div = try? link.getElementsByClass("home-rows-videos-div").first(),
                          let videoCode = (try? link.absUrl("href"))?.toVideoCode(),
                          let coverUrl = try? div.select("img").first()?.absUrl("src"),
                          let title = try? div.select("div[class$=title]").first()?.text()
                    else { continue }
                    relatedAnimes.append(HanimeInfo(title: title, coverUrl: coverUrl, videoCode: videoCode, itemType: .simplified))
                }
            } else {
                relatedAnimes = extractHanimeInfo(from: related)
            }
        }

        // Video URLs
        var videoUrls: [(resolution: String, link: HanimeLink)] = []
        let resolutionOrder = [("1080P", 0), ("720P", 1), ("480P", 2), ("240P", 3)]
        var resSlots: [Int: (String, HanimeLink)] = [:]

        if let videoEl = try? body.select("video[id=player]").first() {
            let sources = try? videoEl.children()
            for source in sources ?? Elements() {
                let size = (try? source.attr("size")) ?? ""
                let resolution = size.isEmpty ? "Unknown" : size + "P"
                let srcUrl = (try? source.absUrl("src")) ?? ""
                let mediaType = try? source.attr("type")
                let subtype = mediaType?.components(separatedBy: "/")[safe: 1]
                let link = HanimeLink(url: srcUrl, subtype: subtype)
                if let (_, idx) = resolutionOrder.first(where: { $0.0 == resolution }) {
                    resSlots[idx] = (resolution, link)
                } else {
                    resSlots[4] = ("Unknown", link)
                }
            }
        } else {
            // Fallback: extract from script tag
            if let playerWrapper = try? body.select("div[id=player-div-wrapper]").first() {
                let scripts = try playerWrapper.select("script")
                for script in scripts {
                    let data = (try? script.data()) ?? ""
                    if data.isEmpty { continue }
                    let pattern = /const source = '(.+)'/
                    if let match = data.firstMatch(of: pattern) {
                        let url = String(match.1)
                        resSlots[4] = ("Unknown", HanimeLink(url: url, subtype: nil))
                        break
                    }
                }
            }
        }

        videoUrls = [0, 1, 2, 3, 4].compactMap { resSlots[$0] }
        let coverUrl = (try? body.select("video[id=player]").first()?.absUrl("poster")) ?? ""

        // Artist
        let artistAvatarUrl = (try? body.select("div.video-details-wrapper > div > a > div > img[style*='position: absolute'][style*='border-radius: 50%']").first()?.attr("src")) ?? ""
        let artistNameEl = try? body.getElementById("video-artist-name")
        let artistName = try? artistNameEl?.text().trimmingCharacters(in: .whitespaces)
        let artistGenre = try? artistNameEl?.nextElementSibling()?.text().trimmingCharacters(in: .whitespaces)
        let subscribeForm = try? body.getElementById("video-subscribe-form")
        let artistPost: HanimeVideo.Artist.POST? = subscribeForm.flatMap { form in
            guard
                let userId = try? form.select("input[name=subscribe-user-id]").first()?.attr("value"),
                let artistId = try? form.select("input[name=subscribe-artist-id]").first()?.attr("value"),
                let status = try? form.select("input[name=subscribe-status]").first()?.attr("value")
            else { return nil }
            return HanimeVideo.Artist.POST(userId: userId, artistId: artistId, isSubscribed: status == "1")
        }
        let artist: HanimeVideo.Artist? = {
            guard let name = artistName, let genre = artistGenre, !name.isEmpty else { return nil }
            return HanimeVideo.Artist(name: name, avatarUrl: artistAvatarUrl, genre: genre, post: artistPost)
        }()

        let originalComic = try? body.select("a.video-comic-btn").first()?.attr("href")

        return HanimeVideo(
            title: title, coverUrl: coverUrl, chineseTitle: chineseTitle,
            introduction: introduction, uploadTime: uploadTime, views: views,
            videoUrls: videoUrls, tags: tags, myList: myList, playlist: playlist,
            relatedHanimes: relatedAnimes, artist: artist,
            favTimes: (favTimes ?? nil), isFav: isFav,
            csrfToken: csrfToken, currentUserId: currentUserId, originalComic: originalComic
        )
    }

    // MARK: - Comments

    static func comments(_ jsonBody: String) throws -> VideoComments {
        guard
            let data = jsonBody.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let commentHTML = json["comments"] as? String
        else { throw HanimeError.parseError("comment JSON decode failed") }

        let doc = try SwiftSoup.parse(commentHTML, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")
        let currentUserId = try? body.select("input[name=comment-user-id]").first()?.attr("value")

        guard let commentStart = try? body.getElementById("comment-start") else {
            return VideoComments([], currentUserId: currentUserId, csrfToken: csrfToken)
        }

        let allChildren = try commentStart.children()
        var chunks: [[Element]] = []
        var current: [Element] = []
        for el in allChildren {
            current.append(el)
            if current.count == 4 {
                chunks.append(current)
                current = []
            }
        }
        if !current.isEmpty { chunks.append(current) }

        let commentList: [VideoComments.VideoComment] = chunks.compactMap { elements -> VideoComments.VideoComment? in
            guard let wrapperTag = try? Tag.valueOf("div") else { return nil }
            let wrapper = Element(wrapperTag, "")
            elements.forEach { try? wrapper.appendChild($0) }

            guard
                let avatar = try? wrapper.select("img").first()?.absUrl("src"),
                let textClass = try? wrapper.getElementsByClass("comment-index-text"),
                let nameDate = try? textClass.first(),
                let username = try? nameDate.select("a").first()?.ownText().trimmingCharacters(in: .whitespaces),
                let date = try? nameDate.select("span").first()?.ownText().trimmingCharacters(in: .whitespaces),
                let content = try? textClass[safe: 1]?.text()
            else { return nil }

            let hasMoreReplies = (try? wrapper.select("div[class^=load-replies-btn]").first()) != nil
            let thumbUp = (try? wrapper.getElementById("comment-like-form-wrapper")?.select("span[style]")[safe: 1]?.text()).flatMap { Int($0) }
            let id = (try? wrapper.select("div[id^=reply-section-wrapper]").first()?.id())?.components(separatedBy: "-").last

            let foreignId = try? wrapper.getElementById("foreign_id")?.attr("value")
            let isPositive = (try? wrapper.getElementById("is_positive")?.attr("value")) == "1"
            let likeUserId = try? wrapper.select("input[name=comment-like-user-id]").first()?.attr("value")
            let likesCount = (try? wrapper.select("input[name=comment-likes-count]").first()?.attr("value")).flatMap { Int($0) }
            let likesSum = (try? wrapper.select("input[name=comment-likes-sum]").first()?.attr("value")).flatMap { Int($0) }
            let likeStatus = (try? wrapper.select("input[name=like-comment-status]").first()?.attr("value")) == "1"
            let unlikeStatus = (try? wrapper.select("input[name=unlike-comment-status]").first()?.attr("value")) == "1"
            let replyCountText = (try? wrapper.select("div.load-replies-btn").first()?.text()) ?? ""
            let replyCount = replyCountText.firstMatch(of: /\d+/).map { Int(String($0.output)) } ?? nil
            let reportableId = try? wrapper.select("span.report-btn").first()?.attr("data-reportable-id")
            let reportableType = try? wrapper.select("span.report-btn").first()?.attr("data-reportable-type")

            return VideoComments.VideoComment(
                avatar: avatar, username: username, date: date, content: content,
                thumbUp: thumbUp, isChildComment: false, hasMoreReplies: hasMoreReplies,
                replyCount: replyCount, id: id,
                post: VideoComments.VideoComment.POST(
                    foreignId: foreignId, isPositive: isPositive, likeUserId: likeUserId,
                    commentLikesCount: likesCount, commentLikesSum: likesSum,
                    likeCommentStatus: likeStatus, unlikeCommentStatus: unlikeStatus
                ),
                redirectUrl: "", reportableId: reportableId, reportableType: reportableType
            )
        }

        return VideoComments(commentList, currentUserId: currentUserId, csrfToken: csrfToken)
    }

    // MARK: - Comment Replies

    static func commentReplies(_ jsonBody: String) throws -> VideoComments {
        guard
            let data = jsonBody.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let replyHTML = json["replies"] as? String
        else { throw HanimeError.parseError("reply JSON decode failed") }

        let doc = try SwiftSoup.parse(replyHTML, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        guard let replyStart = try? body.select("div[id^=reply-start]").first() else {
            return VideoComments([])
        }

        let children = try replyStart.children()
        var replies: [VideoComments.VideoComment] = []

        var i = 0
        while i < children.count - 1 {
            let basic = children[i]
            let post = children[i + 1]
            i += 2

            guard
                let avatar = try? basic.select("img").first()?.absUrl("src"),
                let textClass = try? basic.getElementsByClass("comment-index-text"),
                let nameDate = try? textClass.first(),
                let username = try? nameDate.select("a").first()?.ownText().trimmingCharacters(in: .whitespaces),
                let date = try? nameDate.select("span").first()?.ownText().trimmingCharacters(in: .whitespaces),
                let content = try? textClass[safe: 1]?.text()
            else { continue }

            let thumbUp = (try? post.select("span[style]")[safe: 1]?.text()).flatMap { Int($0) }
            let foreignId = try? post.getElementById("foreign_id")?.attr("value")
            let isPositive = (try? post.getElementById("is_positive")?.attr("value")) == "1"
            let likeUserId = try? post.select("input[name=comment-like-user-id]").first()?.attr("value")
            let likesCount = (try? post.select("input[name=comment-likes-count]").first()?.attr("value")).flatMap { Int($0) }
            let likesSum = (try? post.select("input[name=comment-likes-sum]").first()?.attr("value")).flatMap { Int($0) }
            let likeStatus = (try? post.select("input[name=like-comment-status]").first()?.attr("value")) == "1"
            let unlikeStatus = (try? post.select("input[name=unlike-comment-status]").first()?.attr("value")) == "1"
            let reportableId = try? basic.select("span.report-btn").first()?.attr("data-reportable-id")
            let reportableType = try? basic.select("span.report-btn").first()?.attr("data-reportable-type")

            replies.append(VideoComments.VideoComment(
                avatar: avatar, username: username, date: date, content: content,
                thumbUp: thumbUp, isChildComment: true, hasMoreReplies: false,
                replyCount: nil, id: nil,
                post: VideoComments.VideoComment.POST(
                    foreignId: foreignId, isPositive: isPositive, likeUserId: likeUserId,
                    commentLikesCount: likesCount, commentLikesSum: likesSum,
                    likeCommentStatus: likeStatus, unlikeCommentStatus: unlikeStatus
                ),
                redirectUrl: nil, reportableId: reportableId, reportableType: reportableType
            ))
        }

        return VideoComments(replies)
    }

    // MARK: - My List Items

    static func myListItems(_ html: String) throws -> MyListItems<HanimeInfo> {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()
        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")
        let desc = try? body.getElementById("playlist-show-description")?.ownText()
        let container = try? body.getElementsByClass("horizontal-row").first()
        let items = container.map { extractHanimeInfo(from: $0, selector: "div[class^=user-tab-item-wrapper]") } ?? []
        return MyListItems(items: items, description: desc, csrfToken: csrfToken)
    }

    static func playlistItems(_ html: String) throws -> MyListItems<HanimeInfo> {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()
        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")
        let desc = try? body.select("p.playlist-description").first()?.text()
        let container = try? body.getElementsByClass("playlist-video-list").first()
        let items = container.map { extractHanimeInfo(from: $0, selector: "div[class^=user-tab-item-wrapper]") } ?? []
        return MyListItems(items: items, description: desc, csrfToken: csrfToken)
    }

    // MARK: - Playlists

    static func playlists(_ html: String) throws -> Playlists {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()
        let csrfToken = try? body.select("input[name=_token]").first()?.attr("value")
        let items = try body.getElementsByClass("user-tab-item-wrapper")
        let playlistList: [Playlists.Playlist] = items.compactMap { item -> Playlists.Playlist? in
            guard
                let listCode = (try? item.select("a[class=video-link]").first()?.absUrl("href"))?.components(separatedBy: "=").last,
                let title = try? item.select("div[class=title]").first()?.ownText(),
                !listCode.isEmpty, !title.isEmpty
            else { return nil }
            let totalText = (try? item.select("div[class=stat-item]").first()?.text()) ?? ""
            let total = Int(totalText.filter { $0.isNumber }) ?? -1
            let coverUrl = try? item.select("img[class=main-thumb]").first()?.attr("src")
            return Playlists.Playlist(listCode: listCode, title: title, total: total, coverUrl: coverUrl)
        }
        return Playlists(playlists: playlistList, csrfToken: csrfToken)
    }

    // MARK: - Subscriptions

    static func subscriptions(_ html: String) throws -> MySubscriptions {
        let doc = try SwiftSoup.parse(html, base)
        let body = try doc.body() ?? { throw HanimeError.parseError("no body") }()

        let maxPage = parseMaxPage(body)

        guard
            let artistsRoot = try? body.select("div.subscriptions-nav").first(),
            let videosRoot = try? body.select("div.content-padding-new").first()
        else {
            return MySubscriptions(subscriptions: [], subscriptionVideos: [], maxPage: maxPage)
        }

        let artists: [SubscriptionItem] = try artistsRoot.select("div.subscriptions-artist-card").compactMap { card in
            let imgs = try card.select("img")
            guard
                let avatar = try? imgs[safe: 1]?.absUrl("src"),
                let name = try? card.select("div.card-mobile-title").first()?.text().trimmingCharacters(in: .whitespaces),
                !name.isEmpty
            else { return nil }
            return SubscriptionItem(artistName: name, avatar: avatar)
        }

        let videoCards = try videosRoot.select("div[class^=video-item-container]")
        let videos: [SubscriptionVideoItem] = videoCards.compactMap { card -> SubscriptionVideoItem? in
            guard
                let href = try? card.select("a[class^=video-link]").first()?.absUrl("href"),
                let videoCode = href.firstMatch(of: /watch\?v=(\d+)/).map({ String($0.1) }),
                let coverUrl = try? card.select("img[class^=main-thumb]").first()?.absUrl("src")
            else { return nil }
            let title = (try? card.attr("title").trimmingCharacters(in: .whitespaces)) ?? ""
            let thumbContainer = try? card.select("div[class^=thumb-container]")
            let duration = try? thumbContainer?.select("div[class^=duration]").first()?.text()
            let views = try? thumbContainer?.select("div[class^=stat-item]")[safe: 1]?.text()
            let artistText = (try? card.select("div.subtitle a").first()?.text().trimmingCharacters(in: .whitespaces)) ?? ""
            var artist = ""; var uploadTime = ""
            if artistText.contains("•") {
                let parts = artistText.split(separator: "•").map { $0.trimmingCharacters(in: .whitespaces) }
                artist = parts[safe: 0] ?? ""; uploadTime = parts[safe: 1] ?? ""
            }
            return SubscriptionVideoItem(
                title: title, coverUrl: coverUrl, videoCode: videoCode,
                duration: duration, views: views, reviews: nil, currentArtist: artist, uploadTime: uploadTime
            )
        }

        return MySubscriptions(subscriptions: artists, subscriptionVideos: videos, maxPage: maxPage)
    }

    private static func parseMaxPage(_ body: Element) -> Int {
        let links = (try? body.select("ul.pagination").last()?.select("a.page-link[href]")) ?? Elements()
        return links.compactMap { link -> Int? in
            guard let href = try? link.attr("href"),
                  let match = href.firstMatch(of: /[?&]page=(\d+)/) else { return nil }
            return Int(String(match.1))
        }.max() ?? 1
    }
}

// MARK: - Safe subscript helpers

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard index >= 0, index < count else { return nil }
        return self[index]
    }
}

private extension Elements {
    subscript(safe index: Int) -> Element? {
        let arr = array()
        guard index >= 0, index < arr.count else { return nil }
        return arr[index]
    }
}

private extension Element {
    func videoCodeFromWatchLink() -> String? {
        let links = (try? select("a[href]")) ?? Elements()
        for link in links {
            let href = (try? link.absUrl("href")) ?? (try? link.attr("href")) ?? ""
            guard href.contains("watch?v="), let code = href.toVideoCode(), !code.isEmpty else {
                continue
            }
            return code
        }
        return nil
    }
}

private extension Array where Element == Substring {
    subscript(safe index: Int) -> String? {
        guard index >= 0, index < count else { return nil }
        return String(self[index])
    }
}

extension String {
    func toVideoCode() -> String? {
        guard let match = self.firstMatch(of: /watch\?v=(\d+)/) else { return nil }
        return String(match.1)
    }
}
