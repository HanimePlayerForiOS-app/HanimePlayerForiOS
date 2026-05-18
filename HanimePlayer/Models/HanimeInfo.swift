import Foundation

struct HanimeInfo: Identifiable, Sendable {
    enum ItemType: Int, Sendable {
        case normal = 0
        case simplified = 1
    }

    var id: String { videoCode }
    let title: String
    let coverUrl: String
    let videoCode: String
    let duration: String?
    let views: String?
    let uploadTime: String?
    let genre: String?
    let isPlaying: Bool
    let itemType: ItemType
    let reviews: String?
    let currentArtist: String?
    let watched: Bool

    init(
        title: String,
        coverUrl: String,
        videoCode: String,
        duration: String? = nil,
        views: String? = nil,
        uploadTime: String? = nil,
        genre: String? = nil,
        isPlaying: Bool = false,
        itemType: ItemType = .normal,
        reviews: String? = nil,
        currentArtist: String? = nil,
        watched: Bool = false
    ) {
        self.title = title
        self.coverUrl = coverUrl
        self.videoCode = videoCode
        self.duration = duration
        self.views = views
        self.uploadTime = uploadTime
        self.genre = genre
        self.isPlaying = isPlaying
        self.itemType = itemType
        self.reviews = reviews
        self.currentArtist = currentArtist
        self.watched = watched
    }
}
