import SwiftUI

@MainActor
@Observable
final class FavoritesViewModel {
    var state: PageLoadingState<[HanimeInfo]> = .idle
    var items: [HanimeInfo] = []
    private var page = 1
    private var hasMore = true
    var listType: MyListType = .favVideo
    /// When non-nil, the view shows a custom playlist (path `/playlist?list=<code>`).
    var playlistCode: String? = nil

    func load(userId: String) async {
        guard case .idle = state else { return }
        state = .loading
        await fetchPage(userId: userId)
    }

    func loadNext(userId: String) async {
        guard hasMore, case .success = state else { return }
        page += 1
        await fetchPage(userId: userId)
    }

    func refresh(userId: String) async {
        items = []; page = 1; hasMore = true; state = .idle
        await load(userId: userId)
    }

    private func fetchPage(userId: String) async {
        do {
            let result: MyListItems<HanimeInfo>
            if let listCode = playlistCode {
                result = try await HanimeService.shared.getPlaylistItems(listCode: listCode, page: page)
            } else {
                result = try await HanimeService.shared.getMyListItems(userId: userId, listType: listType, page: page)
            }
            if result.items.isEmpty {
                hasMore = false
                state = items.isEmpty ? .noMoreData : .success(items)
            } else {
                items.append(contentsOf: result.items)
                state = .success(items)
            }
        } catch {
            state = .failure(error)
        }
    }

    func delete(videoCode: String) async {
        let playlistId = playlistCode ?? listType.rawValue
        try? await HanimeService.shared.deleteFromMyList(playlistId: playlistId, videoCode: videoCode)
        items.removeAll { $0.videoCode == videoCode }
        state = .success(items)
    }
}

struct FavoritesView: View {
    let userId: String
    var listType: MyListType = .favVideo
    /// Optional custom-playlist listCode. When set, the view loads `/playlist?list=...`
    /// instead of the built-in `likes`/`saves` lists.
    var playlistCode: String? = nil

    @State private var vm = FavoritesViewModel()
    let columns = [GridItem(.flexible()), GridItem(.flexible())]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch vm.state {
            case .idle:
                Color.clear.onAppear {
                    vm.listType = listType
                    vm.playlistCode = playlistCode
                    Task { await vm.load(userId: userId) }
                }
            case .loading where vm.items.isEmpty:
                LoadingView()
            case .noMoreData where vm.items.isEmpty:
                EmptyStateView(message: "暂无内容")
            default:
                grid
            }
        }
        .navigationTitle(navTitle)
        .refreshable { await vm.refresh(userId: userId) }
    }

    private var navTitle: String {
        if playlistCode != nil { return "播放列表" }
        return listType == .favVideo ? "我的收藏" : "稍后观看"
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(vm.items) { info in
                    HanimeCardView(info: info, width: (UIScreen.main.bounds.width - 48) / 2)
                        .contextMenu {
                            Button(role: .destructive) {
                                Task { await vm.delete(videoCode: info.videoCode) }
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                        }
                        .onAppear {
                            if info.id == vm.items.last?.id {
                                Task { await vm.loadNext(userId: userId) }
                            }
                        }
                }
            }
            .padding()
        }
    }
}
