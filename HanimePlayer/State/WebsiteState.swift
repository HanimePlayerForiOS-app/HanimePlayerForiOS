import Foundation

enum WebsiteState<T: Sendable>: Sendable {
    case idle
    case loading
    case success(T)
    case failure(Error)
}

enum PageLoadingState<T: Sendable>: Sendable {
    case idle
    case loading
    case success(T)
    case noMoreData
    case failure(Error)
}
