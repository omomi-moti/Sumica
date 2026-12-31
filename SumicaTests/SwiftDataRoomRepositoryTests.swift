import Foundation
import SwiftData
import Testing
@testable import Sumica

/// 本物の SwiftData で、読み書きを確かめる
struct SwiftDataRoomRepositoryTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).store")

    private func open() throws -> SwiftDataRoomRepository { try SwiftDataRoomRepository(url: url) }

    private var full: RoomRecord {
        var record = room()
        record.cleaningDays = [.bath: [1, 4]]
        record.promises = [CleaningPromise(kind: .bed, cue: .sleep, date: noon.addingTimeInterval(11 * 3_600))]
        record.days = [noon.dayKey: .init(kind: .desk, isAnswered: true, handled: [.desk, .bath])]
        record.session = CleaningSession(kind: .desk, startedAt: noon)
        record.areas[0].cleanedAt = noon
        return record
    }

    @Test func 保存した部屋を開き直すと同じ値になる() throws {
        let record = full
        try open().save(record)
        #expect(try open().load() == record)
    }

    @Test func 区画を減らして保存し直しても残りはそのまま() throws {
        let repository = try open()
        var record = full
        try repository.save(record)
        record.areas.removeAll { $0.kind == .bath }
        record.layout.zones.removeAll { $0.kind == .bath }
        try repository.save(record)
        #expect(try open().load() == record)
    }

    @Test func 消すと部屋がない状態に戻る() throws {
        let repository = try open()
        try repository.save(full)
        try repository.delete()
        #expect(try open().load() == nil)
    }

    /// ウィジェットと共有する場所へ移すと、前の版で作った部屋を見失う
    @Test func 部屋の記録はアプリ専用の場所に置く() {
        let url = SwiftDataRoomRepository.configuration(url: nil).url
        #expect(url.deletingLastPathComponent().standardizedFileURL == URL.applicationSupportDirectory.standardizedFileURL)
    }

    // MARK: - 項目が足りないとき

    @Test func 向きや色の項目がない家具も読める() throws {
        let item = try JSONDecoder().decode(RoomLayout.Item.self, from: Data(#"{"kind":"bed","x":1,"z":2}"#.utf8))
        #expect(item.kind == .bed)
        #expect(item.turn == 0)
        #expect(item.swatch == nil)
    }

    /// 前の版に戻したときや、家具をやめたときに起きる
    @Test func 知らない家具があっても部屋を開け書き戻しても失わない() throws {
        let original = full
        try open().save(original)
        try rewriteLayout { $0.replacingOccurrences(of: "\"beanbag\"", with: "\"aquarium\"") }

        var opened = try #require(try open().load())
        #expect(opened.layout.items == original.layout.items.filter { $0.kind != .beanbag })
        opened.layout.items.removeAll { $0.kind == .plant }
        try open().save(opened)

        // その家具を知っている版で開き直す
        try rewriteLayout { $0.replacingOccurrences(of: "\"aquarium\"", with: "\"beanbag\"") }
        let restored = try #require(try open().load()).layout.items
        #expect(restored.count == original.layout.items.count - 1)
        #expect(restored.first { $0.kind == .beanbag } == original.layout.items.first { $0.kind == .beanbag })
    }

    private func rewriteLayout(_ change: (String) -> String) throws {
        let schema = Schema([Room.self, Area.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let room = try #require(try container.mainContext.fetch(FetchDescriptor<Room>()).first)
        let before = String(decoding: try #require(room.layoutData), as: UTF8.self), after = change(before)
        #expect(after != before)
        room.layoutData = Data(after.utf8)
        try container.mainContext.save()
    }

    // MARK: - 読めないとき

    @Test func 壊れた記録は空の部屋とみなさず投げる() throws {
        try open().save(full)
        let schema = Schema([Room.self, Area.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        try container.mainContext.fetch(FetchDescriptor<Room>()).first?.planData = Data("{".utf8)
        try container.mainContext.save()
        #expect(throws: (any Error).self) { try open().load() }
    }

    @Test func 保存先を開けないときは投げる() throws {
        // SQLite ではないファイルを置いておく
        try Data(repeating: 7, count: 4_096).write(to: url)
        #expect(throws: (any Error).self) { try open().load() }
        #expect(try Data(contentsOf: url) == Data(repeating: 7, count: 4_096))
    }
}
