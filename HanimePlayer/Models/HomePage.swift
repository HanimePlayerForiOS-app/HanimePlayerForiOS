import Foundation

struct HomePage: Sendable {
    let csrfToken: String?
    let avatarUrl: String?
    let username: String?
    let userId: String
    let banner: Banner?
    let latestHanime: [HanimeInfo]
    let latestRelease: [HanimeInfo]
    let ecchiAnime: [HanimeInfo]
    let shortEpisodeAnime: [HanimeInfo]
    let twoPointFiveDAnime: [HanimeInfo]
    let threeDCG: [HanimeInfo]
    let motionAnime: [HanimeInfo]
    let twoDAnime: [HanimeInfo]
    let aiGenerated: [HanimeInfo]
    let mmd: [HanimeInfo]
    let cosplay: [HanimeInfo]
    let watchingNow: [HanimeInfo]
    let newAnimeTrailer: [HanimeInfo]

    struct Banner: Sendable {
        let title: String
        let description: String?
        let picUrl: String
        let videoCode: String?
    }

    var categories: [(name: String, videos: [HanimeInfo])] {
        [
            ("最新上市", latestRelease),
            ("最新上传", latestHanime),
            ("里番", ecchiAnime),
            ("泡面番", shortEpisodeAnime),
            ("Motion Anime", motionAnime),
            ("3DCG", threeDCG),
            ("2.5D", twoPointFiveDAnime),
            ("2D", twoDAnime),
            ("AI生成", aiGenerated),
            ("MMD", mmd),
            ("Cosplay", cosplay),
            ("他们在看", watchingNow),
            ("新番预告", newAnimeTrailer),
        ].filter { !$0.videos.isEmpty }
    }
}
