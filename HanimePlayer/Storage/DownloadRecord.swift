import Foundation
import SwiftData

enum DownloadState: Int, Codable {
    case queued = 0
    case downloading = 1
    case paused = 2
    case finished = 3
    case error = 4
}

@Model
final class DownloadRecord {
    @Attribute(.unique) var videoCode: String
    var quality: String
    var title: String
    var coverUrl: String
    var coverLocalPath: String?
    var videoLocalPath: String
    var videoUrl: String
    var totalBytes: Int64
    var downloadedBytes: Int64
    var stateRaw: Int
    var addedDate: Date
    var groupId: Int
    var resumeData: Data?

    var state: DownloadState {
        get { DownloadState(rawValue: stateRaw) ?? .error }
        set { stateRaw = newValue.rawValue }
    }

    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(downloadedBytes) / Double(totalBytes)
    }

    var isFinished: Bool { state == .finished }
    var isDownloading: Bool { state == .downloading }

    init(videoCode: String, quality: String, title: String, coverUrl: String, videoLocalPath: String, videoUrl: String, groupId: Int = 1) {
        self.videoCode = videoCode
        self.quality = quality
        self.title = title
        self.coverUrl = coverUrl
        self.videoLocalPath = videoLocalPath
        self.videoUrl = videoUrl
        self.totalBytes = 0
        self.downloadedBytes = 0
        self.stateRaw = DownloadState.queued.rawValue
        self.addedDate = .now
        self.groupId = groupId
    }
}
