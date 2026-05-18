import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var cfVM = CloudflareViewModel()

    var body: some View {
        TabView {
            Tab("主页", systemImage: "house.fill") {
                NavigationStack {
                    HomeView()
                        .navigationDestination(for: String.self, destination: routeDestination)
                }
            }

            Tab("搜索", systemImage: "magnifyingglass") {
                NavigationStack {
                    SearchView(vm: SearchViewModel())
                        .navigationDestination(for: String.self, destination: routeDestination)
                }
            }

            Tab("排行", systemImage: "chart.bar.fill") {
                NavigationStack {
                    RankingView()
                        .navigationDestination(for: String.self, destination: routeDestination)
                }
            }

            Tab("下载", systemImage: "arrow.down.circle.fill") {
                NavigationStack {
                    DownloadView()
                        .navigationDestination(for: String.self, destination: routeDestination)
                }
            }

            Tab("账户", systemImage: "person.circle.fill") {
                NavigationStack {
                    AccountView()
                        .navigationDestination(for: String.self, destination: routeDestination)
                }
            }
        }
        .environment(cfVM)
        .sheet(isPresented: $cfVM.isPresentingChallenge) {
            if let url = cfVM.challengeURL {
                NavigationStack {
                    CookieWebView(
                        url: url,
                        onCookiesChanged: { cookies in
                            let cf = cookies.filter { $0.name == "cf_clearance" }
                            guard !cf.isEmpty else { return }
                            Task { await cfVM.resolve(cookies: cf) }
                        }
                    )
                    .ignoresSafeArea()
                    .navigationTitle("安全验证")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .presentationDetents([.large])
            }
        }
    }

    @ViewBuilder
    private func routeDestination(_ value: String) -> some View {
        if value.hasPrefix("tag:") {
            let tag = String(value.dropFirst(4))
            TagSearchView(tag: HanimeVideo.Tag(name: tag, query: nil, searchKey: tag))
        } else if !value.isEmpty {
            VideoView(videoCode: value)
        }
    }
}

struct TagSearchView: View {
    let tag: HanimeVideo.Tag
    @State private var vm = SearchViewModel()

    var body: some View {
        SearchView(vm: vm)
            .navigationTitle("#\(tag.name)")
            .task { await vm.applyVideoTag(tag) }
    }
}
