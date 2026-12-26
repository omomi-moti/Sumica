import Foundation
@testable import Sumica

func room(_ kinds: [AreaKind] = AreaKind.allCases, cleanedAgo elapsed: TimeInterval = 5 * day) -> RoomRecord {
    RoomRecord(
        createdAt: noon.addingTimeInterval(-10 * day),
        areas: kinds.map { RoomRecord.Area(kind: $0, lastVerifiedCleanAt: noon.addingTimeInterval(-elapsed)) }, layout: .initial
    )
}
