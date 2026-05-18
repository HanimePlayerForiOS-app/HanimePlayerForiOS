import SwiftUI

@MainActor
@Observable
final class SearchViewModel {
    var results: [HanimeInfo] = []
    var state: PageLoadingState<[HanimeInfo]> = .idle
    var filters = SearchFilters()
    private var currentPage = 1
    private var hasMore = true

    func search() async {
        currentPage = 1
        hasMore = true
        results = []
        state = .loading
        await loadPage()
    }

    func loadNextPage() async {
        guard hasMore, case .success = state else { return }
        currentPage += 1
        await loadPage()
    }

    private func loadPage() async {
        do {
            var f = filters
            f.page = currentPage
            let newItems = try await HanimeService.shared.search(filters: f)
            if newItems.isEmpty {
                hasMore = false
                state = results.isEmpty ? .noMoreData : .success(results)
            } else {
                results.append(contentsOf: newItems)
                state = .success(results)
            }
        } catch {
            state = .failure(error)
        }
    }

    func applyTag(_ tag: String) async {
        filters = SearchFilters()
        filters.tags = [tag]
        await search()
    }

    func applyVideoTag(_ tag: HanimeVideo.Tag) async {
        filters = SearchFilters()
        if let query = tag.query, !query.isEmpty {
            filters.query = query
        }
        if let searchKey = tag.searchKey, !searchKey.isEmpty {
            filters.tags = [searchKey]
        }
        await search()
    }

    func applySort(_ sort: String) async {
        filters = SearchFilters()
        filters.sort = sort
        await search()
    }
}
