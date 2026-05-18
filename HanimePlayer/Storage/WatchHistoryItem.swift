import Foundation
import SwiftData

@Model
final class WatchHistoryItem {
    @Attribute(.unique) var videoCode: String
    var title: String
    var coverUrl: String
    var releaseDate: Date?
    var watchDate: Date
    var progressSeconds: Double

    init(videoCode: String, title: String, coverUrl: String, releaseDate: Date? = nil, watchDate: Date = .now, progressSeconds: Double = 0) {
        self.videoCode = videoCode
        self.title = title
        self.coverUrl = coverUrl
        self.releaseDate = releaseDate
        self.watchDate = watchDate
        self.progressSeconds = progressSeconds
    }
}
