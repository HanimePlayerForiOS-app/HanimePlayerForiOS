import Foundation

struct SearchFilters: Sendable {
    var query: String = ""
    var genre: String = ""
    var sort: String = ""
    var tags: Set<String> = []
    var brands: Set<String> = []
    var releaseDate: String = ""  // "yyyy-MM" format
    var duration: String = ""
    var broadMatch: Bool = false
    var page: Int = 1

    func toQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if !query.isEmpty { items.append(.init(name: "query", value: query)) }
        if !genre.isEmpty { items.append(.init(name: "genre", value: genre)) }
        if !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if !releaseDate.isEmpty { items.append(.init(name: "date", value: releaseDate)) }
        if !duration.isEmpty { items.append(.init(name: "duration", value: duration)) }
        if broadMatch { items.append(.init(name: "broad", value: "1")) }
        items.append(.init(name: "page", value: "\(page)"))
        for tag in tags { items.append(.init(name: "tags[]", value: tag)) }
        for brand in brands { items.append(.init(name: "brands[]", value: brand)) }
        return items
    }

    var isEmpty: Bool {
        query.isEmpty && genre.isEmpty && sort.isEmpty && tags.isEmpty &&
        brands.isEmpty && releaseDate.isEmpty && duration.isEmpty
    }
}

// MARK: - Static filter options (from Android SearchOption.kt)

enum SearchOption {
    static let genres = ["", "裏番", "泡麵番", "Motion Anime", "3DCG", "2.5D", "2D", "AI生成", "MMD", "Cosplay"]
    static let sorts = [
        "",
        "最新上市",
        "最新上傳",
        "本日排行",
        "本週排行",
        "本月排行",
        "觀看次數",
        "讚好比例",
        "他們在看",
        "時長最長",
    ]
    static let rankingSorts = ["本日排行", "本週排行", "本月排行"]
    static let durations = ["", "short", "medium", "long"]
    static let durationLabels = ["全部", "短片 (< 4分钟)", "中片 (4-20分钟)", "长片 (> 20分钟)"]
}
