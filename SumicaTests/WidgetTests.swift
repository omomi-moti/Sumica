import Foundation
import Testing
@testable import Sumica

/// ウィジェットが、先の時刻の分まで正しく出せるか
struct WidgetTests {
    private let calendar = PickupCalendar(calendar: .current)
    private let deadline = ClockTime(hour: 8)

    /// `noon` は水曜。4 が水曜、5 が木曜、6 が金曜
    private func bin(_ kind: TrashKind, _ weekdays: Set<Int>, answeredFor: Date? = nil) -> TrashBin {
        var bin = TrashBin(kind, now: noon)
        bin.weekdays = weekdays
        bin.answeredFor = answeredFor
        return bin
    }

    @Test func 近い順に並べてあと何日かを数える() {
        let coming = calendar.coming([bin(.burnable, [6]), bin(.plastic, [5])], deadline: deadline, now: noon)
        #expect(coming.map(\.kind) == [.plastic, .burnable])
        #expect(coming.map(\.daysLeft) == [1, 2])
    }

    @Test func 同じ日ならもとの並びを保つ() {
        #expect(calendar.coming([bin(.burnable, [5]), bin(.plastic, [5])], deadline: deadline, now: noon).map(\.kind) == [.burnable, .plastic])
    }

    @Test func 当日は締め切りまで今日と出し過ぎたら次の回に替わる() {
        let bins = [bin(.burnable, [4])]
        #expect(calendar.coming(bins, deadline: deadline, now: at(0, 7.9)).map(\.daysLeft) == [0])
        #expect(calendar.coming(bins, deadline: deadline, now: at(0, 8)).map(\.daysLeft) == [7])
    }

    @Test func 出したと答えた分は次の回に替わる() {
        #expect(calendar.coming([bin(.burnable, [4], answeredFor: at(0))], deadline: deadline, now: at(0, 7)).map(\.daysLeft) == [7])
        #expect(calendar.coming([bin(.burnable, [5], answeredFor: at(1))], deadline: deadline, now: noon).map(\.daysLeft) == [8])
    }

    @Test func ごみの日を決めていない種類と収集のない期間は出さない() {
        #expect(calendar.coming([bin(.burnable, [])], deadline: deadline, now: noon).isEmpty)
        let closed = PickupCalendar(off: [OffPeriod(from: at(1), until: at(2))], calendar: .current)
        #expect(closed.coming([bin(.burnable, [5])], deadline: deadline, now: noon).map(\.daysLeft) == [8])
    }

    @Test func 替わりうる時刻は日付の境目と締め切り() {
        #expect(calendar.turningPoints(deadline: deadline, from: noon, days: 2) == [at(1), at(1, 8), at(2), at(2, 8)])
    }

    @Test func 休んでいる間は部屋が汚れない() {
        let desk = AreaSnapshot(id: UUID(), kind: .desk, lastVerifiedCleanAt: noon, halfLife: day)
        var snapshot = WidgetSnapshot(areas: [desk], bins: [], deadline: deadline, closures: [], aways: [])
        #expect(abs(snapshot.dirtiness(at: at(2, 12))[0].value - 0.75) < 0.001)
        snapshot.aways = [OffPeriod(from: noon, until: at(1, 12))]
        #expect(abs(snapshot.dirtiness(at: at(2, 12))[0].value - 0.5) < 0.001)
    }

    @Test func 写真は過ぎた日数と昼夜で選ぶ() {
        let album = RoomAlbum(takenAt: noon)
        #expect(album.file(at: noon, calendar: .current) == RoomAlbum.file(daysLater: 0, isNight: false))
        #expect(album.file(at: at(0, 20), calendar: .current) == RoomAlbum.file(daysLater: 0, isNight: true))
        #expect(album.file(at: at(2, 12), calendar: .current) == RoomAlbum.file(daysLater: 1, isNight: false))
        #expect(album.file(at: at(30, 12), calendar: .current) == RoomAlbum.file(daysLater: 7, isNight: false))
    }

    @Test func 書いた写しをそのまま読み戻せる() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let folder = WidgetFolder(url: url)
        #expect(folder.snapshot == nil)
        let snapshot = WidgetSnapshot(
            areas: [AreaSnapshot(id: UUID(), kind: .bed, lastVerifiedCleanAt: noon, halfLife: day)], bins: [bin(.paper, [2])],
            deadline: deadline, closures: [OffPeriod(from: at(8), until: at(12))], aways: []
        )
        try folder.write(snapshot)
        #expect(folder.snapshot == snapshot)
    }

    @Test func タップで開く先をURLから読み取る() {
        #expect(WidgetKind(url: WidgetKind.pickup.url) == .pickup)
        #expect(WidgetKind(url: WidgetKind.room.url) == .room)
        #expect(WidgetKind(url: URL(string: "https://example.com/room")!) == nil)
    }

    @Test func 時間を進めている間の記録は渡さない() throws {
        let hand = Hand(), clock = hand.clock, settings = SettingsStore(defaults: emptyDefaults())
        let garage = try GarageStore(repository: InMemoryGarageRepository(), settings: settings, clock: clock)
        let room = try RoomStore(repository: InMemoryRoomRepository(), settings: settings, clock: clock)
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let folder = WidgetFolder(url: url), widgets = WidgetUpdater(room: room, garage: garage, settings: settings, clock: clock, kit: Kit(), folder: folder)
        garage.onChange = { widgets.update() }
        garage.toggleWeekday(5, for: .burnable)
        let before = try #require(folder.snapshot)
        clock.travel(to: 3 * day)
        garage.takeOut([.burnable])
        #expect(folder.snapshot == before)
        clock.returnToNow()
        #expect(folder.snapshot?.bins == garage.bins)
        #expect(folder.snapshot?.bins.first?.takenOutAt == nil)
    }
}
