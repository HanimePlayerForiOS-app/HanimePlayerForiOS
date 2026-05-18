import SwiftUI
import SwiftData

struct VideoView: View {
    let videoCode: String

    @State private var vm = VideoViewModel()
    @Environment(\.modelContext) private var modelContext
    @State private var showDownloadSheet = false
    @State private var showPlaylistSheet = false
    @State private var showCreatePlaylistDialog = false
    @State private var newPlaylistTitle = ""
    @State private var newPlaylistDesc = ""

    var body: some View {
        Group {
            switch vm.state {
            case .idle:
                Color.clear.onAppear { Task { await vm.load(code: videoCode, modelContext: modelContext) } }
            case .loading:
                LoadingView()
            case .success(let video):
                videoContent(video)
            case .failure(let error):
                ErrorView(error: error) { Task { await vm.load(code: videoCode, modelContext: modelContext) } }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { vm.cleanup() }
    }

    @ViewBuilder
    private func videoContent(_ video: HanimeVideo) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Player
                if let player = vm.player {
                    PlayerSurfaceView(player: player)
                        .aspectRatio(16/9, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                }

                VStack(alignment: .leading, spacing: 12) {
                    // Title + actions
                    titleSection(video)
                    Divider()
                    // Artist
                    if let artist = video.artist {
                        artistSection(artist)
                        Divider()
                    }
                    // Meta
                    metaSection(video)
                    // Tags
                    if !video.tags.isEmpty {
                        tagsSection(video.tags)
                        Divider()
                    }
                    // Series playlist
                    if let playlist = video.playlist, !playlist.videos.isEmpty {
                        playlistSection(playlist)
                        Divider()
                    }
                    // Related
                    if !video.relatedHanimes.isEmpty {
                        relatedSection(video.relatedHanimes)
                        Divider()
                    }
                    // Comments
                    commentsSection(video)
                }
                .padding()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Resolution picker
                if video.videoUrls.count > 1 {
                    Menu {
                        ForEach(video.videoUrls, id: \.resolution) { res in
                            Button {
                                vm.selectResolution(res.resolution)
                            } label: {
                                Label(
                                    res.resolution,
                                    systemImage: res.resolution == vm.selectedResolution ? "checkmark" : ""
                                )
                            }
                        }
                    } label: {
                        Text(vm.selectedResolution.isEmpty ? "画质" : vm.selectedResolution)
                            .font(.subheadline)
                    }
                }
                // Download
                Button {
                    showDownloadSheet = true
                } label: {
                    Image(systemName: "arrow.down.circle")
                }
                // Favorite
                Button {
                    Task { await vm.toggleFavorite() }
                } label: {
                    Image(systemName: video.isFav ? "heart.fill" : "heart")
                        .foregroundStyle(video.isFav ? .red : .primary)
                }
                // Playlist
                Button {
                    showPlaylistSheet = true
                } label: {
                    Image(systemName: "text.badge.plus")
                }
            }
        }
        .confirmationDialog("选择下载画质", isPresented: $showDownloadSheet, titleVisibility: .visible) {
            ForEach(video.videoUrls, id: \.resolution) { res in
                Button(res.resolution) {
                    Task {
                        try? await DownloadManager.shared.startDownload(
                            videoCode: videoCode,
                            title: video.title,
                            coverUrl: video.coverUrl,
                            videoUrl: res.link.url,
                            quality: res.resolution,
                            fileExtension: res.link.fileExtension
                        )
                    }
                }
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("播放列表", isPresented: $showPlaylistSheet, titleVisibility: .visible) {
            if let myList = video.myList {
                ForEach(myList.myListInfo, id: \.code) { item in
                    Button(item.isSelected ? "移除：\(item.title)" : "添加：\(item.title)") {
                        Task {
                            try? await vm.togglePlaylist(listCode: item.code, isChecked: !item.isSelected)
                        }
                    }
                }
            }
            Button("新建播放列表") {
                newPlaylistTitle = ""
                newPlaylistDesc = ""
                showCreatePlaylistDialog = true
            }
            Button("取消", role: .cancel) {}
        }
        .alert("新建播放列表", isPresented: $showCreatePlaylistDialog) {
            TextField("标题", text: $newPlaylistTitle)
            TextField("描述（可选）", text: $newPlaylistDesc)
            Button("创建") {
                let title = newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return }
                Task {
                    try? await vm.createPlaylist(title: title, description: newPlaylistDesc)
                    showPlaylistSheet = true
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("创建后可直接把当前影片添加进去")
        }
    }

    private func titleSection(_ video: HanimeVideo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(video.title)
                .font(.headline)
            if let cn = video.chineseTitle {
                Text(cn).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func artistSection(_ artist: HanimeVideo.Artist) -> some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: artist.avatarUrl))
                .frame(width: 44, height: 44)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(artist.name).font(.subheadline.bold())
                Text(artist.genre).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let post = artist.post {
                Button {
                    Task { await vm.toggleArtistSubscription() }
                } label: {
                    Text(artist.isSubscribed ? "已订阅" : "订阅")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func metaSection(_ video: HanimeVideo) -> some View {
        HStack(spacing: 16) {
            if let views = video.views {
                Label(views + " 次", systemImage: "eye")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let date = video.uploadTime {
                Label(date, systemImage: "calendar")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let fav = video.favTimes {
                Label("\(fav)", systemImage: "heart")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func tagsSection(_ tags: [HanimeVideo.Tag]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(tags) { tag in
                    NavigationLink {
                        TagSearchView(tag: tag)
                    } label: {
                        Text("#\(tag.name)")
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func playlistSection(_ playlist: HanimeVideo.Playlist) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = playlist.playlistName {
                Text(name).font(.headline)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(playlist.videos) { info in
                        HanimeCardView(info: info)
                            .overlay(alignment: .topTrailing) {
                                if info.isPlaying {
                                    Image(systemName: "play.fill")
                                        .foregroundStyle(.white)
                                        .padding(6)
                                        .background(.ultraThinMaterial)
                                        .clipShape(Circle())
                                        .padding(6)
                                }
                            }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func relatedSection(_ related: [HanimeInfo]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("相关视频").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(related) { info in
                        HanimeCardView(info: info)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder
    private func commentsSection(_ video: HanimeVideo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await vm.loadComments(code: videoCode) }
            } label: {
                Label("评论", systemImage: "bubble.left.and.bubble.right")
                    .font(.headline)
            }
            .buttonStyle(.plain)

            switch vm.commentsState {
            case .loading:
                ProgressView().padding()
            case .success(let comments):
                ForEach(comments.comments) { comment in
                    CommentRowView(comment: comment)
                }
            case .failure(let error):
                Text(error.localizedDescription)
                    .font(.caption).foregroundStyle(.red)
            default:
                EmptyView()
            }
        }
    }
}

struct CommentRowView: View {
    let comment: VideoComments.VideoComment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CachedAsyncImage(url: URL(string: comment.avatar))
                .frame(width: 36, height: 36)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(comment.username).font(.caption.bold())
                    Spacer()
                    Text(comment.date).font(.caption2).foregroundStyle(.secondary)
                }
                Text(comment.content).font(.subheadline)
                if let likes = comment.thumbUp {
                    Label("\(likes)", systemImage: "hand.thumbsup")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
