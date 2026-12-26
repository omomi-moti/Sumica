import Foundation

/// 掃除の曜日。曜日の番号は `Calendar` と同じで、1 が日曜。
/// 決めた日に縛らない。前の日までに済ませていれば聞かず、できなかった日は次の空いている日に回す
enum CleaningSchedule {
    typealias Days = [AreaKind: Set<Int>]

    /// できなかった場所を、何日後まで回すか
    private static let carryDays = 3

    static func isScheduled(_ kind: AreaKind, on day: Date, days: Days, calendar: Calendar) -> Bool {
        days[kind]?.contains(calendar.component(.weekday, from: day)) ?? false
    }

    /// その日が掃除の日で、まだ済んでいない場所。汚れている順
    static func due(_ areas: [AreaSnapshot], on startOfDay: Date, days: Days, calendar: Calendar) -> [AreaKind] {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfDay) ?? startOfDay
        return areas
            .filter { isScheduled($0.kind, on: startOfDay, days: days, calendar: calendar) && $0.lastVerifiedCleanAt < yesterday }
            .sorted { Upkeep.dirtiness(of: $0, now: startOfDay) > Upkeep.dirtiness(of: $1, now: startOfDay) }
            .map(\.kind)
    }

    /// その日に聞く場所。画面も通知もこれで決め、聞く場所を食い違わせない。
    /// - Parameters:
    ///   - handled: 掃除の日に、もう返事を済ませた場所
    ///   - asked: その日にもう聞いた場所。日中に掃除しても、問いは変えない
    static func question(
        _ areas: [AreaSnapshot], on startOfDay: Date, days: Days, handled: [AreaKind] = [], asked: AreaKind? = nil, calendar: Calendar
    ) -> AreaKind? {
        if let next = due(areas, on: startOfDay, days: days, calendar: calendar).first(where: { !handled.contains($0) }) { return next }
        if let asked, areas.contains(where: { $0.kind == asked }) { return asked }
        // 掃除の日は、決めた場所のほかは聞かない
        guard !areas.contains(where: { isScheduled($0.kind, on: startOfDay, days: days, calendar: calendar) }) else { return nil }
        return fallback(areas, on: startOfDay, days: days, calendar: calendar)
    }

    /// 掃除の日ではない日に聞く場所。できなかった場所、曜日を決めていない場所の順。どちらもなければ休み
    private static func fallback(_ areas: [AreaSnapshot], on startOfDay: Date, days: Days, calendar: Calendar) -> AreaKind? {
        let missed = areas.filter { area in
            (1...carryDays).contains { back in
                guard let day = calendar.date(byAdding: .day, value: -back, to: startOfDay),
                      let before = calendar.date(byAdding: .day, value: -1, to: day) else { return false }
                return isScheduled(area.kind, on: day, days: days, calendar: calendar) && area.lastVerifiedCleanAt < before
            }
        }
        let free = areas.filter { days[$0.kind]?.isEmpty ?? true }
        return Upkeep.dirtiest(missed.isEmpty ? free : missed, at: startOfDay)?.kind
    }
}
