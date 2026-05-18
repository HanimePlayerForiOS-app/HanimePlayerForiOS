import Foundation

struct VideoComments: Sendable {
    let comments: [VideoComment]
    let currentUserId: String?
    let csrfToken: String?

    init(_ comments: [VideoComment], currentUserId: String? = nil, csrfToken: String? = nil) {
        self.comments = comments
        self.currentUserId = currentUserId
        self.csrfToken = csrfToken
    }

    struct VideoComment: Identifiable, Sendable {
        let avatar: String
        let username: String
        let date: String
        let content: String
        var thumbUp: Int?
        let isChildComment: Bool
        let hasMoreReplies: Bool
        let replyCount: Int?
        let id: String?
        let post: POST
        let redirectUrl: String?
        let reportableId: String?
        let reportableType: String?

        var realReplyId: String { post.foreignId ?? (id ?? "-1") }

        func incLikesCount(cancel: Bool = false) -> VideoComment {
            guard let t = thumbUp else { return self }
            return VideoComment(
                avatar: avatar, username: username, date: date, content: content,
                thumbUp: t + (cancel ? -1 : 1), isChildComment: isChildComment,
                hasMoreReplies: hasMoreReplies, replyCount: replyCount, id: id,
                post: POST(
                    foreignId: post.foreignId, isPositive: post.isPositive, likeUserId: post.likeUserId,
                    commentLikesCount: post.commentLikesCount, commentLikesSum: post.commentLikesSum,
                    likeCommentStatus: !cancel, unlikeCommentStatus: false
                ),
                redirectUrl: redirectUrl, reportableId: reportableId, reportableType: reportableType
            )
        }

        func decLikesCount(cancel: Bool = false) -> VideoComment {
            guard let t = thumbUp else { return self }
            return VideoComment(
                avatar: avatar, username: username, date: date, content: content,
                thumbUp: t - (cancel ? -1 : 1), isChildComment: isChildComment,
                hasMoreReplies: hasMoreReplies, replyCount: replyCount, id: id,
                post: POST(
                    foreignId: post.foreignId, isPositive: post.isPositive, likeUserId: post.likeUserId,
                    commentLikesCount: post.commentLikesCount, commentLikesSum: post.commentLikesSum,
                    likeCommentStatus: false, unlikeCommentStatus: !cancel
                ),
                redirectUrl: redirectUrl, reportableId: reportableId, reportableType: reportableType
            )
        }

        struct POST: Sendable {
            let foreignId: String?
            var isPositive: Bool
            let likeUserId: String?
            var commentLikesCount: Int?
            var commentLikesSum: Int?
            var likeCommentStatus: Bool
            var unlikeCommentStatus: Bool

            init(
                foreignId: String? = nil, isPositive: Bool = false, likeUserId: String? = nil,
                commentLikesCount: Int? = nil, commentLikesSum: Int? = nil,
                likeCommentStatus: Bool = false, unlikeCommentStatus: Bool = false
            ) {
                self.foreignId = foreignId; self.isPositive = isPositive
                self.likeUserId = likeUserId; self.commentLikesCount = commentLikesCount
                self.commentLikesSum = commentLikesSum; self.likeCommentStatus = likeCommentStatus
                self.unlikeCommentStatus = unlikeCommentStatus
            }
        }
    }
}
