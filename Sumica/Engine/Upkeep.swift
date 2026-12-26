import Foundation

/// 汚れ度と、そこから決まる問い・通知。現在時刻は必ず引数で受け取り、`Date()` は呼ばない
enum Upkeep {

    // MARK: - 汚れ度

    static func dirtiness(lastVerifiedCleanAt: Date, now: Date, halfLife: TimeInterval) -> Double {
        assert(halfLife > 0)
        let elapsed = max(0, now.timeIntervalSince(lastVerifiedCleanAt))
        return 1 - pow(0.5, elapsed / max(halfLife, 1))
    }

    static func dirtiness(of area: AreaSnapshot, now: Date) -> Double {
        dirtiness(lastVerifiedCleanAt: area.lastVerifiedCleanAt, now: now, halfLife: area.halfLife)
    }

    /// ratio は汚れ度の軸で効かせる。
    /// 時間軸で効かせると、長く空いた区画は汚れ度がほとんど下がらず、掃除した分が見た目に残らなかった
    static func partiallyCleaned(lastVerifiedCleanAt: Date, now: Date, ratio: Double, halfLife: TimeInterval) -> Date {
        let before = dirtiness(lastVerifiedCleanAt: lastVerifiedCleanAt, now: now, halfLife: halfLife)
        let after = min(before * (1 - min(max(ratio, 0), 1)), 0.999)
        return now.addingTimeInterval(halfLife * log2(1 - after))
    }

    // MARK: - 問いと通知

    /// `date` の時点で最も汚れている区画。同じ汚れ方なら、先に並んでいるほう
    static func dirtiest(_ areas: [AreaSnapshot], at date: Date) -> AreaSnapshot? {
        areas.max { dirtiness(of: $0, now: date) < dirtiness(of: $1, now: date) }
    }

    /// `date` に通知で聞いてよいほど汚れているか。部屋を作ってから7日間は、汚れ度に関係なく聞く
    static func shouldAsk(_ area: AreaSnapshot, createdAt: Date, at date: Date) -> Bool {
        date.timeIntervalSince(createdAt) < 7 * 86_400 || dirtiness(of: area, now: date) >= Tuning.notificationThreshold
    }
}
