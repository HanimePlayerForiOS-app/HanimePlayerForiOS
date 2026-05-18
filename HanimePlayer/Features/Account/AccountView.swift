import SwiftUI

@MainActor
@Observable
final class AccountViewModel {
    var isLoggedIn = false
    var userId: String = ""

    init() {
        refresh()
    }

    func refresh() {
        userId = UserDefaults.standard.string(forKey: UDKey.savedUserId) ?? ""
        isLoggedIn = UserDefaults.standard.bool(forKey: UDKey.isLoggedIn) && !userId.isEmpty
    }

    func logout() async {
        await CookieManager.shared.clearAll()
        await CookieManager.shared.clearWebSessionData()
        refresh()
    }
}

struct AccountView: View {
    @State private var vm = AccountViewModel()

    var body: some View {
        Group {
            if vm.isLoggedIn {
                loggedInView
            } else {
                LoginView()
                    .onAppear { vm.refresh() }
            }
        }
        .navigationTitle("账户")
        .onAppear { vm.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .loginSuccess)) { _ in
            vm.refresh()
        }
        .refreshable {
            _ = try? await HanimeService.shared.verifyLogin()
            vm.refresh()
        }
    }

    @ViewBuilder
    private var loggedInView: some View {
        List {
            Section("我的内容") {
                NavigationLink {
                    SubscriptionView(defaultArtistName: nil)
                } label: {
                    Label("订阅", systemImage: "bell.fill")
                }
                NavigationLink {
                    FavoritesView(userId: vm.userId, listType: .favVideo)
                } label: {
                    Label("我的收藏", systemImage: "heart.fill")
                }
                NavigationLink {
                    FavoritesView(userId: vm.userId, listType: .watchLater)
                } label: {
                    Label("稍后观看", systemImage: "clock.fill")
                }
                NavigationLink {
                    PlaylistsView(userId: vm.userId)
                } label: {
                    Label("播放列表", systemImage: "list.bullet")
                }
            }

            Section {
                Button(role: .destructive) {
                    Task { await vm.logout() }
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
        .navigationTitle("账户")
    }
}
