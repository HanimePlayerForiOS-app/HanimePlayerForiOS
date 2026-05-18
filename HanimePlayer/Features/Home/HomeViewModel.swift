import SwiftUI

@MainActor
@Observable
final class HomeViewModel {
    var state: WebsiteState<HomePage> = .idle

    func load() async {
        guard case .idle = state else { return }
        state = .loading
        do {
            state = .success(try await HanimeService.shared.getHomePage())
        } catch {
            state = .failure(error)
        }
    }

    func refresh() async {
        state = .idle
        await load()
    }
}
