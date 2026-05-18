import SwiftUI

struct HomeView: View {
    @State private var vm = HomeViewModel()

    var body: some View {
        Group {
            switch vm.state {
            case .idle:
                Color.clear.onAppear { Task { await vm.load() } }
            case .loading:
                LoadingView()
            case .success(let page):
                homeContent(page)
            case .failure(let error):
                ErrorView(error: error) { Task { await vm.refresh() } }
            }
        }
        .navigationTitle("HanimePlayer")
        .refreshable { await vm.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .cloudflareResolved)) { _ in
            Task { await vm.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .loginSuccess)) { _ in
            Task { await vm.refresh() }
        }
    }

    @ViewBuilder
    private func homeContent(_ page: HomePage) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20, pinnedViews: []) {
                if let banner = page.banner {
                    BannerView(banner: banner)
                        .padding(.horizontal, -16)
                }

                ForEach(page.categories, id: \.name) { category in
                    if !category.videos.isEmpty {
                        categoryRow(name: category.name, videos: category.videos)
                    }
                }
            }
            .padding(.vertical)
        }
    }

    private func categoryRow(name: String, videos: [HanimeInfo]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.headline)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(videos) { info in
                        HanimeCardView(info: info)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct BannerView: View {
    let banner: HomePage.Banner

    var body: some View {
        NavigationLink(value: banner.videoCode ?? "") {
            ZStack(alignment: .bottomLeading) {
                CachedAsyncImage(url: URL(string: banner.picUrl))
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()

                LinearGradient(
                    gradient: Gradient(colors: [.clear, .black.opacity(0.8)]),
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(banner.title)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    if let desc = banner.description {
                        Text(desc)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                }
                .padding()
            }
        }
        .buttonStyle(.plain)
        .disabled(banner.videoCode == nil)
    }
}

extension Notification.Name {
    static let cloudflareResolved = Notification.Name("cloudflareResolved")
    static let loginSuccess = Notification.Name("loginSuccess")
    static let subscriptionChanged = Notification.Name("subscriptionChanged")
}
