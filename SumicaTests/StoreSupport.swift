import Foundation
@testable import Sumica

struct Broken: Error {}

/// メモリの上だけの保存先。`error` を入れると保存に失敗する
final class InMemoryRoomRepository: RoomRepository {
    var saved: RoomRecord?
    var error: (any Error)?
    private(set) var saveCount = 0

    init(_ saved: RoomRecord? = nil) { self.saved = saved }

    func load() throws -> RoomRecord? { saved }
    func save(_ room: RoomRecord) throws {
        if let error { throw error }
        saved = room
        saveCount += 1
    }
    func delete() throws {
        if let error { throw error }
        saved = nil
    }
}

final class InMemoryGarageRepository: GarageRepository {
    var saved: GarageRecord?
    init(_ saved: GarageRecord? = nil) { self.saved = saved }

    func load() throws -> GarageRecord? { saved }
    func save(_ garage: GarageRecord) throws { saved = garage }
}

/// ほかのテストや本物の設定と混ざらない、空の `UserDefaults`
func emptyDefaults() -> UserDefaults {
    let name = "test-" + UUID().uuidString, defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

func room(_ kinds: [AreaKind] = AreaKind.allCases, cleanedAgo elapsed: TimeInterval = 5 * day) -> RoomRecord {
    RoomRecord(
        createdAt: noon.addingTimeInterval(-10 * day),
        areas: kinds.map { RoomRecord.Area(kind: $0, lastVerifiedCleanAt: noon.addingTimeInterval(-elapsed)) }, layout: .initial
    )
}

func stillClock() -> AppClock { AppClock(real: { noon }) }

/// 手で進められる時計
final class Hand {
    var now = noon
    var clock: AppClock { AppClock(real: { self.now }) }
}
