import SwiftUI

@MainActor
@Observable
final class PlaylistsViewModel {
    var state: WebsiteState<Playlists> = .idle

    func load(userId: String) async {
        state = .loading
        do {
            state = .success(try await HanimeService.shared.getPlaylists(userId: userId, page: 1))
        } catch {
            state = .failure(error)
        }
    }

    func createPlaylist(userId: String, title: String, desc: String) async {
        do {
            try await HanimeService.shared.createPlaylist(videoCode: "", title: title, desc: desc)
            await load(userId: userId)
        } catch {
            state = .failure(error)
        }
    }
}

struct PlaylistsView: View {
    let userId: String
    @State private var vm = PlaylistsViewModel()
    let columns = [GridItem(.flexible()), GridItem(.flexible())]
    @State private var showCreateDialog = false
    @State private var newTitle = ""
    @State private var newDesc = ""

    var body: some View {
        Group {
            switch vm.state {
            case .idle:
                Color.clear.onAppear { Task { await vm.load(userId: userId) } }
            case .loading:
                LoadingView()
            case .success(let data):
                if data.playlists.isEmpty {
                    EmptyStateView(message: "暂无播放列表")
                } else {
                    playlistGrid(data.playlists)
                }
            case .failure(let error):
                ErrorView(error: error) { Task { await vm.load(userId: userId) } }
            }
        }
        .navigationTitle("播放列表")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newTitle = ""
                    newDesc = ""
                    showCreateDialog = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建播放列表")
            }
        }
        .refreshable { await vm.load(userId: userId) }
        .alert("新建播放列表", isPresented: $showCreateDialog) {
            TextField("标题", text: $newTitle)
            TextField("描述（可选）", text: $newDesc)
            Button("创建") {
                let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return }
                Task { await vm.createPlaylist(userId: userId, title: title, desc: newDesc) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("创建后可在视频页把影片添加进该列表")
        }
    }

    private func playlistGrid(_ playlists: [Playlists.Playlist]) -> some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(playlists) { playlist in
                    NavigationLink {
                        FavoritesView(
                            userId: userId,
                            playlistCode: playlist.listCode
                        )
                        .navigationTitle(playlist.title)
                    } label: {
                        playlistCard(playlist)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }

    private func playlistCard(_ playlist: Playlists.Playlist) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CachedAsyncImage(url: URL(string: playlist.coverUrl ?? ""))
                .frame(height: 100)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(playlist.title)
                .font(.subheadline.bold())
                .lineLimit(2)
            Text(playlist.total > 0 ? "\(playlist.total) 个视频" : "0 个视频")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
