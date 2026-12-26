import Foundation

enum TrashKind: String, Codable, CaseIterable, Identifiable {
    case burnable, plastic, bottles, paper, nonBurnable

    var id: Self { self }

    /// 何日でいっぱいになるか。ふつうの一人暮らしを仮に置いた値で、「もういっぱい」で直せる
    var typicalFullDays: Double {
        switch self {
        case .burnable: 4
        case .plastic: 7
        case .bottles: 14
        case .paper: 21
        case .nonBurnable: 45
        }
    }
}

/// ガレージに置く、ごみ1種類ぶんの記録
struct TrashBin: Codable, Equatable, Identifiable {
    let kind: TrashKind
    /// 収集の曜日。1 が日曜
    var weekdays: Set<Int> = []
    /// 第何週か。空なら毎週
    var weeks: Set<Int> = []
    var fullDays: Double
    var emptiedAt: Date
    /// 袋にまとめて、出口に置いた時刻
    var baggedAt: Date?
    /// まとめた袋を、どの収集日に出すか
    var baggedFor: Date?
    var takenOutAt: Date?
    /// 出したか、出さないと答えた、いちばん新しい収集日
    var answeredFor: Date?
    /// ごみの日を決めた時刻
    var scheduledAt: Date?

    var id: TrashKind { kind }

    init(_ kind: TrashKind, now: Date) {
        self.kind = kind
        fullDays = kind.typicalFullDays
        // 使い始めたとき、入れ物が空とは限らない
        emptiedAt = now.addingTimeInterval(-kind.typicalFullDays * 0.35 * 86_400)
    }
}

extension TrashBin {
    /// 項目を足すときは、ここに `?? 既定値` で足す。以前の版の記録にはその項目がない
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = try values.decode(TrashKind.self, forKey: .kind)
        weekdays = try values.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? []
        weeks = try values.decodeIfPresent(Set<Int>.self, forKey: .weeks) ?? []
        fullDays = try values.decodeIfPresent(Double.self, forKey: .fullDays) ?? kind.typicalFullDays
        emptiedAt = try values.decode(Date.self, forKey: .emptiedAt)
        baggedAt = try values.decodeIfPresent(Date.self, forKey: .baggedAt)
        baggedFor = try values.decodeIfPresent(Date.self, forKey: .baggedFor)
        answeredFor = try values.decodeIfPresent(Date.self, forKey: .answeredFor)
        scheduledAt = try values.decodeIfPresent(Date.self, forKey: .scheduledAt)
        takenOutAt = try values.decodeIfPresent(Date.self, forKey: .takenOutAt)
    }
}
