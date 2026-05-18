import SwiftUI
import AVFoundation
import SwiftData

@MainActor
@Observable
final class VideoViewModel {
    var state: WebsiteState<HanimeVideo> = .idle
    var commentsState: WebsiteState<VideoComments> = .idle
    var selectedResolution: String = ""
    var player: AVPlayer?
    private var videoCode: String = ""
    private var saveProgressTask: Task<Void, Never>?

    func load(code: String, modelContext: ModelContext) async {
        videoCode = code
        state = .loading
        do {
            let video = try await HanimeService.shared.getVideo(code: code)
            state = .success(video)

            // Auto-select best available resolution
            if selectedResolution.isEmpty || video.videoUrls.first(where: { $0.resolution == selectedResolution }) == nil {
                selectedResolution = video.videoUrls.first?.resolution ?? ""
            }
            if let link = video.videoUrls.first(where: { $0.resolution == selectedResolution })?.link {
                setupPlayer(url: link.url)
            }

            // Save/update watch history
            upsertHistory(video: video, modelContext: modelContext)
            startProgressSaving(modelContext: modelContext)
        } catch {
            state = .failure(error)
        }
    }

    func selectResolution(_ resolution: String) {
        guard case .success(let video) = state,
              let link = video.videoUrls.first(where: { $0.resolution == resolution })?.link else { return }
        selectedResolution = resolution
        let currentTime = player?.currentTime()
        setupPlayer(url: link.url)
        if let time = currentTime, time.seconds > 0 {
            player?.seek(to: time)
        }
        player?.play()
    }

    private func setupPlayer(url: String) {
        guard let videoURL = URL(string: url) else { return }
        // Video CDN requires User-Agent but no cookies
        let asset = AVURLAsset(url: videoURL, options: [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": userAgent]
        ])
        let item = AVPlayerItem(asset: asset)
        if let existing = player {
            existing.replaceCurrentItem(with: item)
        } else {
            player = AVPlayer(playerItem: item)
        }
        player?.play()
    }

    func loadComments(code: String) async {
        commentsState = .loading
        do {
            commentsState = .success(try await HanimeService.shared.getComments(type: "video", id: code))
        } catch {
            commentsState = .failure(error)
        }
    }

    func toggleFavorite() async {
        guard case .success(let video) = state else { return }
        do {
            try await HanimeService.shared.toggleFavorite(
                videoCode: videoCode,
                isFav: video.isFav,
                userId: video.currentUserId
            )
            state = .success(video.isFav ? video.decFavTime() : video.incFavTime())
        } catch {}
    }

    func toggleArtistSubscription() async {
        guard case .success(let video) = state,
              let artist = video.artist,
              let post = artist.post else { return }

        // Optimistic UI update so the button reacts immediately.
        let expectedSubscribed = !artist.isSubscribed
        state = .success(video.withArtistSubscription(expectedSubscribed))

        do {
            try await HanimeService.shared.toggleSubscription(
                userId: post.userId,
                artistId: post.artistId,
                isSubscribed: artist.isSubscribed
            )
            try await refreshVideoMetadata()
            NotificationCenter.default.post(name: .subscriptionChanged, object: nil)
        } catch {
            // Revert optimistic change on failure.
            state = .success(video)
            print("toggleArtistSubscription failed: \(error)")
        }
    }

    func togglePlaylist(listCode: String, isChecked: Bool) async throws {
        try await HanimeService.shared.addToPlaylist(listCode: listCode, videoCode: videoCode, isChecked: isChecked)
        try await refreshVideoMetadata()
    }

    func createPlaylist(title: String, description: String) async throws {
        try await HanimeService.shared.createPlaylist(videoCode: videoCode, title: title, desc: description)
        try await refreshVideoMetadata()
    }

    private func refreshVideoMetadata() async throws {
        let newVideo = try await HanimeService.shared.getVideo(code: videoCode)
        state = .success(newVideo)
    }

    private func upsertHistory(video: HanimeVideo, modelContext: ModelContext) {
        let code = videoCode
        let descriptor = FetchDescriptor<WatchHistoryItem>(
            predicate: #Predicate { $0.videoCode == code }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.watchDate = .now
            existing.title = video.title
        } else {
            modelContext.insert(WatchHistoryItem(
                videoCode: code,
                title: video.title,
                coverUrl: video.coverUrl
            ))
        }
    }

    private func startProgressSaving(modelContext: ModelContext) {
        saveProgressTask?.cancel()
        saveProgressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self, let player = self.player else { continue }
                let progress = await player.currentTime().seconds
                guard progress > 0 else { continue }
                let code = self.videoCode
                let descriptor = FetchDescriptor<WatchHistoryItem>(
                    predicate: #Predicate { $0.videoCode == code }
                )
                if let item = try? modelContext.fetch(descriptor).first {
                    item.progressSeconds = progress
                }
            }
        }
    }

    func cleanup() {
        saveProgressTask?.cancel()
        player?.pause()
    }
}
