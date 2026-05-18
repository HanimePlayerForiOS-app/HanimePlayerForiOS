import Foundation

enum MyListType: String, Sendable {
    case favVideo = "likes"
    case watchLater = "saves"
}

struct MyListItems<I: Sendable>: Sendable {
    let items: [I]
    let description: String?
    let csrfToken: String?
}

struct Playlists: Sendable {
    let playlists: [Playlist]
    let csrfToken: String?

    struct Playlist: Identifiable, Sendable {
        var id: String { listCode }
        let listCode: String
        let title: String
        let total: Int
        let coverUrl: String?
    }
}

struct MySubscriptions: Sendable {
    let subscriptions: [SubscriptionItem]
    let subscriptionVideos: [SubscriptionVideoItem]
    let maxPage: Int
}

struct SubscriptionItem: Identifiable, Sendable {
    var id: String { "\(artistName)|\(avatar)" }
    let artistName: String
    let avatar: String
}

struct SubscriptionVideoItem: Identifiable, Sendable {
    var id: String { videoCode }
    let title: String
    let coverUrl: String
    let videoCode: String
    let duration: String?
    let views: String?
    let reviews: String?
    let currentArtist: String?
    let uploadTime: String?
}

enum CommentPlace: Sendable {
    case video(code: String)
    case preview(code: String)

    var typeString: String {
        switch self {
        case .video: "video"
        case .preview: "preview"
        }
    }

    var id: String {
        switch self {
        case .video(let c), .preview(let c): c
        }
    }
}
