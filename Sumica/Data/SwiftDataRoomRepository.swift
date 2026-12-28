import Foundation
import SwiftData

final class SwiftDataRoomRepository: RoomRepository {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    /// `Room.planData` に入れる形
    private struct Plan: Codable {
        var cleaningDays: CleaningSchedule.Days = [:]
        var promises: [CleaningPromise] = []
        var session: CleaningSession?
        var days: [Int: RoomRecord.Day] = [:]
    }

    /// - Parameter url: 保存先。nil ならアプリの標準の場所
    init(url: URL? = nil) throws {
        let configuration = Self.configuration(url: url)
        container = try ModelContainer(for: Schema([Room.self, Area.self]), configurations: configuration)
        // 保存に失敗したと分かるよう、保存は `save` の中だけで行う
        context.autosaveEnabled = false
    }

    static func configuration(url: URL?) -> ModelConfiguration {
        let schema = Schema([Room.self, Area.self])
        // iCloud の機能を足しただけで、勝手に同期が始まらないようにする
        if let url { return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none) }
        // ウィジェットと共有する場所があると、何も言わなければそちらに作られ、前の版の部屋を見失う
        return ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .none)
    }

    private func room() throws -> Room? { try context.fetch(FetchDescriptor<Room>()).first }

    func load() throws -> RoomRecord? {
        guard let room = try room() else { return nil }
        // SwiftData の関連は順序を持たないので、並びを宣言順にそろえる
        let areas = AreaKind.allCases.compactMap { kind in
            room.areas.first { $0.kindRaw == kind.rawValue }.map {
                RoomRecord.Area(id: $0.id, kind: kind, lastVerifiedCleanAt: $0.lastVerifiedCleanAt, cleanedCount: $0.cleanedCount, cleanedAt: $0.cleanedAt)
            }
        }
        guard let layout = room.layoutData, let plan = room.planData else { throw CocoaError(.coderValueNotFound) }
        let saved = try JSONDecoder().decode(Plan.self, from: plan)
        return RoomRecord(
            createdAt: room.createdAt, areas: areas, layout: try JSONDecoder().decode(RoomLayout.self, from: layout),
            cleaningDays: saved.cleaningDays, promises: saved.promises, session: saved.session, days: saved.days
        )
    }

    func save(_ record: RoomRecord) throws {
        do {
            let room: Room
            if let saved = try self.room() {
                room = saved
            } else {
                room = Room(createdAt: record.createdAt)
                context.insert(room)
            }
            room.createdAt = record.createdAt
            room.layoutData = try JSONEncoder().encode(record.layout)
            room.planData = try JSONEncoder().encode(Plan(cleaningDays: record.cleaningDays, promises: record.promises, session: record.session, days: record.days))

            let removed = room.areas.filter { area in !record.areas.contains { $0.id == area.id } }
            room.areas.removeAll { area in removed.contains { $0.id == area.id } }
            removed.forEach(context.delete)
            for area in record.areas {
                if let saved = room.areas.first(where: { $0.id == area.id }) {
                    saved.lastVerifiedCleanAt = area.lastVerifiedCleanAt
                    saved.cleanedCount = area.cleanedCount
                    saved.cleanedAt = area.cleanedAt
                } else {
                    room.areas.append(Area(area))
                }
            }
            try context.save()
        } catch {
            // 途中までの変更を残さない。次の `save` は、もう一度全体を書く
            context.rollback()
            throw error
        }
    }

    func delete() throws {
        do {
            for room in try context.fetch(FetchDescriptor<Room>()) { context.delete(room) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
