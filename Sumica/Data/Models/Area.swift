import Foundation
import SwiftData

@Model
final class Area {
    var id: UUID
    var kindRaw: String
    var lastVerifiedCleanAt: Date
    var cleanedCount: Int
    var cleanedAt: Date?

    init(_ area: RoomRecord.Area) {
        id = area.id
        kindRaw = area.kind.rawValue
        lastVerifiedCleanAt = area.lastVerifiedCleanAt
        cleanedCount = area.cleanedCount
        cleanedAt = area.cleanedAt
    }
}
