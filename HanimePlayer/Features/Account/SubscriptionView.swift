import SwiftUI

@MainActor
@Observable
final class SubscriptionViewModel {
    var subscriptions: [SubscriptionItem] = []
    var videos: [SubscriptionVideoItem] = []
    var state: PageLoadingState<[SubscriptionVideoItem]> = .idle
    private var currentPage = 1
    private var hasMore = true
    var selectedArtistName: String? = nil

    func load() async {
        guard case .idle = state else { return }
        state = .loading
        await loadPage()
    }

    func refresh() async {
        currentPage = 1
        hasMore = true
        subscriptions = []
        videos = []
        state = .loading
        await loadPage()
    }

    func selectArtist(_ artistName: String?) {
        selectedArtistName = artistName
    }

    func loadNextPage() async {
        guard hasMore, case .success = state else { return }
        currentPage += 1
        await loadPage()
    }

    private func loadPage() async {
        do {
            let result = try await HanimeService.shared.getSubscriptions(page: currentPage)
            if currentPage == 1 { subscriptions = result.subscriptions }
            if result.subscriptionVideos.isEmpty || currentPage >= result.maxPage {
                hasMore = false
            }
            videos.append(contentsOf: result.subscriptionVideos)
            state = videos.isEmpty ? .noMoreData : .success(videos)
        } catch {
            state = .failure(error)
        }
    }
}

struct SubscriptionView: View {
    @State private var vm = SubscriptionViewModel()
    @State private var isLoggedIn = false
    let columns = [GridItem(.flexible()), GridItem(.flexible())]
    var defaultArtistName: String? = nil

    var body: some View {
        Group {
            if !isLoggedIn {
                EmptyStateView(message: "请先登录", systemImage: "person.crop.circle.badge.exclamationmark")
            } else {
                switch vm.state {
                case .idle:
                    LoadingView()
                case .loading where vm.videos.isEmpty:
                    LoadingView()
                case .noMoreData where vm.videos.isEmpty:
                    EmptyStateView(message: "暂无订阅内容", systemImage: "bell.slash")
                case .failure(let error):
                    ErrorView(error: error) { Task { await vm.refresh() } }
                default:
                    contentView
                }
            }
        }
        .navigationTitle("订阅内容")
        .onAppear { refreshLoginState() }
        .onReceive(NotificationCenter.default.publisher(for: .loginSuccess)) { _ in
            refreshLoginState()
            Task { await vm.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .subscriptionChanged)) { _ in
            Task { await vm.refresh() }
        }
        .task {
            vm.selectArtist(defaultArtistName)
        }
        .refreshable { await vm.refresh() }
    }

    private var contentView: some View {
        ScrollView {
            if !vm.subscriptions.isEmpty {
                subscribedArtists
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(filteredVideos) { item in
                    let info = item.asHanimeInfo
                    HanimeCardView(info: info, width: (UIScreen.main.bounds.width - 48) / 2)
                        .onAppear {
                            if item.id == vm.videos.last?.id {
                                Task { await vm.loadNextPage() }
                            }
                        }
                }
            }
            .padding(.horizontal)
            if case .loading = vm.state {
                ProgressView().padding()
            }
        }
    }

    private var subscribedArtists: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(vm.subscriptions) { artist in
                    VStack(spacing: 6) {
                        CachedAsyncImage(url: URL(string: artist.avatar))
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                        Text(artist.artistName)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .frame(width: 70)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.selectArtist(vm.selectedArtistName == artist.artistName ? nil : artist.artistName)
                    }
                    .overlay {
                        if vm.selectedArtistName == artist.artistName {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.accentColor, lineWidth: 1.5)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func refreshLoginState() {
        let userId = UserDefaults.standard.string(forKey: UDKey.savedUserId) ?? ""
        isLoggedIn = UserDefaults.standard.bool(forKey: UDKey.isLoggedIn) && !userId.isEmpty
        if isLoggedIn, case .idle = vm.state {
            Task { await vm.load() }
        }
    }

    private var filteredVideos: [SubscriptionVideoItem] {
        guard let selectedArtist = vm.selectedArtistName, !selectedArtist.isEmpty else {
            return vm.videos
        }
        return vm.videos.filter { $0.currentArtist == selectedArtist }
    }
}

private extension SubscriptionVideoItem {
    var asHanimeInfo: HanimeInfo {
        HanimeInfo(
            title: title,
            coverUrl: coverUrl,
            videoCode: videoCode,
            duration: duration,
            views: views,
            currentArtist: currentArtist
        )
    }
}
