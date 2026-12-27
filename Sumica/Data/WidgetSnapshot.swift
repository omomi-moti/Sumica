import Foundation

/// アプリからウィジェットへ渡す、記録の写し。ウィジェットは読むだけで、書き戻さない。
/// 元の記録はアプリの側にあるので、読めなくなっても、次にアプリを開いたときに作り直せる
struct WidgetSnapshot: Codable, Equatable {
    var areas: [AreaSnapshot]
    var bins: [TrashBin]
    var deadline: ClockTime
    var closures: [OffPeriod]
    var aways: [OffPeriod]

    func pickups(calendar: Calendar) -> PickupCalendar { PickupCalendar(off: closures + aways, calendar: calendar) }

    /// 休んだ分を除いた、`now` の汚れ度。いちばん汚れている場所から並べる
    func dirtiness(at now: Date) -> [(kind: AreaKind, value: Double)] {
        areas.map { ($0.kind, Upkeep.dirtiness(lastVerifiedCleanAt: aways.shifted($0.lastVerifiedCleanAt, asOf: now), now: now, halfLife: $0.halfLife)) }
            .sorted { $0.value > $1.value }
    }

    func isAway(at now: Date) -> Bool { aways.contains(now) }
}

/// 部屋の写真。汚れは先の日の分まで、光は昼と夜を撮っておき、ウィジェットが時刻に合わせて選ぶ
struct RoomAlbum: Codable, Equatable {
    /// 撮った日から何日後の部屋か
    static let days = [0, 1, 3, 7]

    let takenAt: Date

    static func file(daysLater: Int, isNight: Bool) -> String { "room-\(daysLater)-\(isNight ? "night" : "day").jpg" }

    static func isNight(_ date: Date, calendar: Calendar) -> Bool { !(6..<18).contains(calendar.component(.hour, from: date)) }

    func file(at now: Date, calendar: Calendar) -> String {
        let passed = now.timeIntervalSince(takenAt) / 86_400
        return Self.file(daysLater: Self.days.last { Double($0) <= passed + 0.01 } ?? 0, isNight: Self.isNight(now, calendar: calendar))
    }
}

/// アプリとウィジェットの両方から見える置き場所
struct WidgetFolder {
    let url: URL

    /// App Group の設定がなければ nil
    static var shared: WidgetFolder? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.io.omomi-moti.sumica").map(WidgetFolder.init)
    }

    var snapshot: WidgetSnapshot? { read("snapshot.json") }
    var album: RoomAlbum? { read("album.json") }

    func write(_ snapshot: WidgetSnapshot) throws { try write(JSONEncoder().encode(snapshot), "snapshot.json") }
    func write(_ album: RoomAlbum) throws { try write(JSONEncoder().encode(album), "album.json") }
    func write(photo: Data, _ file: String) throws { try write(photo, file) }
    func photo(_ file: String) -> URL { url.appending(path: file) }
    /// 部屋をやり直したとき、前の部屋を見せ続けない
    func removeAlbum() { try? FileManager.default.removeItem(at: url.appending(path: "album.json")) }

    private func read<Value: Decodable>(_ file: String) -> Value? {
        (try? Data(contentsOf: url.appending(path: file))).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    /// ウィジェットが書きかけを読まないよう、書き終えてから入れ替える
    private func write(_ data: Data, _ file: String) throws { try data.write(to: url.appending(path: file), options: .atomic) }
}
