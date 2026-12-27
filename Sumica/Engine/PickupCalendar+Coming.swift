import Foundation

/// 次に出すごみ1種類ぶん
struct ComingPickup: Equatable, Identifiable {
    let kind: TrashKind
    let date: Date
    /// 今日なら 0
    let daysLeft: Int
    var id: TrashKind { kind }
}

extension PickupCalendar {
    /// 次に出すごみを、近い順に並べる。今日の分は、返事をしたか締め切りを過ぎたら、次の回に替わる
    func coming(_ bins: [TrashBin], deadline: ClockTime, now: Date) -> [ComingPickup] {
        let today = calendar.startOfDay(for: now)
        let isOpen = now < deadline.date(on: today, calendar: calendar)
        return bins.compactMap { bin -> ComingPickup? in
            var date = isOpen && isPickup(bin, on: today) ? today : next(bin, after: today)
            while let answered = date, isAnswered(bin, for: answered) { date = next(bin, after: answered) }
            guard let date else { return nil }
            return ComingPickup(kind: bin.kind, date: date, daysLeft: calendar.dateComponents([.day], from: today, to: date).day ?? 0)
        }
        .enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
    }

    /// `coming` の中身が変わりうる時刻。日付が変わるときと、締め切り
    func turningPoints(deadline: ClockTime, from now: Date, days: Int) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0...days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .flatMap { [$0, deadline.date(on: $0, calendar: calendar)] }
            .filter { $0 > now }
    }
}
