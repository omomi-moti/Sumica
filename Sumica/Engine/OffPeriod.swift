import Foundation

/// 家を空ける期間や、ごみの収集がない期間。`until` ちょうどから元に戻る
struct OffPeriod: Codable, Equatable {
    var from: Date
    var until: Date

    func contains(_ date: Date) -> Bool { from <= date && date < until }
}

extension [OffPeriod] {
    func contains(_ date: Date) -> Bool { contains { $0.contains(date) } }

    /// 休んでいた分だけ後ろへずらした時刻。汚れもごみも、休んでいる間は進まない
    func shifted(_ date: Date, asOf now: Date) -> Date {
        reduce(date) { $0.addingTimeInterval(Swift.max(0, Swift.min($1.until, now).timeIntervalSince(Swift.max($1.from, date)))) }
    }

    /// `shifted` の逆。ずらしたあとの時刻から、記録に残す時刻を求める
    func unshifted(_ date: Date, asOf now: Date) -> Date {
        var cursor = now, left = now.timeIntervalSince(date)
        for off in sorted(by: { $0.from > $1.from }) where off.from < cursor {
            let end = Swift.min(off.until, cursor), active = cursor.timeIntervalSince(end)
            if left <= active { break }
            left -= active
            cursor = off.from
        }
        return cursor.addingTimeInterval(-left)
    }
}
