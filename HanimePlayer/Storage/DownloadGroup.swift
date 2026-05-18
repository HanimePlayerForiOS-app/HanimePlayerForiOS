import Foundation
import SwiftData

@Model
final class DownloadGroup {
    var name: String
    var orderIndex: Int
    @Attribute(.unique) var groupId: Int

    static let defaultGroupId = 1
    static let defaultGroupName = "默认分组"

    init(name: String, orderIndex: Int, groupId: Int) {
        self.name = name
        self.orderIndex = orderIndex
        self.groupId = groupId
    }
}
