import Foundation

/// ガレージについて保存するものの全体
struct GarageRecord: Codable, Equatable {
    /// 使っている種類だけを、`TrashKind` の順に並べる
    var bins: [TrashBin]
    /// 何時までに出すか
    var deadline = ClockTime(hour: 8)
    var isEveOn = false
    var eveTime = ClockTime(hour: 20)
    var isMorningOn = false
    var morningTime = ClockTime(hour: 7)
    /// 通知を入れるかどうかを、もう決めた
    var hasChosenNotification = false
    /// 年末年始など、収集がない期間
    var closures: [OffPeriod] = []
}

extension GarageRecord {
    /// 項目を足すときは、ここに `?? 既定値` で足す。以前の版の記録にはその項目がない
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(bins: try values.decode([TrashBin].self, forKey: .bins))
        deadline = try values.decodeIfPresent(ClockTime.self, forKey: .deadline) ?? deadline
        isEveOn = try values.decodeIfPresent(Bool.self, forKey: .isEveOn) ?? isEveOn
        eveTime = try values.decodeIfPresent(ClockTime.self, forKey: .eveTime) ?? eveTime
        isMorningOn = try values.decodeIfPresent(Bool.self, forKey: .isMorningOn) ?? isMorningOn
        morningTime = try values.decodeIfPresent(ClockTime.self, forKey: .morningTime) ?? morningTime
        hasChosenNotification = try values.decodeIfPresent(Bool.self, forKey: .hasChosenNotification) ?? hasChosenNotification
        closures = try values.decodeIfPresent([OffPeriod].self, forKey: .closures) ?? closures
    }
}

/// ガレージの記録の置き場所
protocol GarageRepository {
    /// まだ何も保存していなければ nil。読めないときは空とみなさず、必ず投げる
    func load() throws -> GarageRecord?
    func save(_ garage: GarageRecord) throws
}

/// 種類は5つまでで増えないので、`UserDefaults` にまとめて書けば足りる
final class UserDefaultsGarageRepository: GarageRepository {
    private static let key = "garage"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() throws -> GarageRecord? {
        try defaults.data(forKey: Self.key).map { try JSONDecoder().decode(GarageRecord.self, from: $0) }
    }

    func save(_ garage: GarageRecord) throws { defaults.set(try JSONEncoder().encode(garage), forKey: Self.key) }
}
