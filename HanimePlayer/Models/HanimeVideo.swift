import Foundation

struct HanimeLink: Sendable {
    let url: String
    let subtype: String?

    var fileExtension: String {
        switch subtype?.lowercased() {
        case "mp4": "mp4"
        case "mpeg": "mpeg"
        case "x-msvideo": "avi"
        case "3gpp": "3gp"
        case "3gpp2": "3g2"
        case "ogg": "ogv"
        case "mp2t": "ts"
        case "webm": "webm"
        default: "mp4"
        }
    }
}

struct HanimeVideo: Sendable {
    let title: String
    let coverUrl: String
    let chineseTitle: String?
    let introduction: String?
    let uploadTime: String?
    let views: String?
    // Ordered highest to lowest resolution
    let videoUrls: [(resolution: String, link: HanimeLink)]
    let tags: [Tag]
    let myList: MyList?
    let playlist: Playlist?
    let relatedHanimes: [HanimeInfo]
    let artist: Artist?
    var favTimes: Int?
    var isFav: Bool
    let csrfToken: String?
    let currentUserId: String?
    let originalComic: String?

    func incFavTime() -> HanimeVideo {
        var copy = self
        copy = HanimeVideo(
            title: title, coverUrl: coverUrl, chineseTitle: chineseTitle,
            introduction: introduction, uploadTime: uploadTime, views: views,
            videoUrls: videoUrls, tags: tags, myList: myList, playlist: playlist,
            relatedHanimes: relatedHanimes, artist: artist,
            favTimes: favTimes.map { $0 + 1 }, isFav: true,
            csrfToken: csrfToken, currentUserId: currentUserId, originalComic: originalComic
        )
        return copy
    }

    func decFavTime() -> HanimeVideo {
        HanimeVideo(
            title: title, coverUrl: coverUrl, chineseTitle: chineseTitle,
            introduction: introduction, uploadTime: uploadTime, views: views,
            videoUrls: videoUrls, tags: tags, myList: myList, playlist: playlist,
            relatedHanimes: relatedHanimes, artist: artist,
            favTimes: favTimes.map { $0 - 1 }, isFav: false,
            csrfToken: csrfToken, currentUserId: currentUserId, originalComic: originalComic
        )
    }

    func withArtistSubscription(_ isSubscribed: Bool) -> HanimeVideo {
        guard let artist else { return self }
        let newPost = artist.post.map {
            Artist.POST(userId: $0.userId, artistId: $0.artistId, isSubscribed: isSubscribed)
        }
        let newArtist = Artist(
            name: artist.name,
            avatarUrl: artist.avatarUrl,
            genre: artist.genre,
            post: newPost
        )
        return HanimeVideo(
            title: title, coverUrl: coverUrl, chineseTitle: chineseTitle,
            introduction: introduction, uploadTime: uploadTime, views: views,
            videoUrls: videoUrls, tags: tags, myList: myList, playlist: playlist,
            relatedHanimes: relatedHanimes, artist: newArtist,
            favTimes: favTimes, isFav: isFav,
            csrfToken: csrfToken, currentUserId: currentUserId, originalComic: originalComic
        )
    }

    struct MyList: Sendable {
        var isWatchLater: Bool
        let myListInfo: [MyListInfo]

        struct MyListInfo: Sendable {
            let code: String
            let title: String
            var isSelected: Bool
        }
    }

    struct Tag: Identifiable, Sendable, Hashable {
        var id: String { "\(query ?? "")|\(searchKey ?? name)" }
        let name: String
        let query: String?
        let searchKey: String?
    }

    struct Playlist: Sendable {
        let playlistName: String?
        let videos: [HanimeInfo]
    }

    struct Artist: Sendable {
        let name: String
        let avatarUrl: String
        let genre: String
        let post: POST?

        var isSubscribed: Bool { post?.isSubscribed == true }

        struct POST: Sendable {
            let userId: String
            let artistId: String
            let isSubscribed: Bool
        }
    }
}
