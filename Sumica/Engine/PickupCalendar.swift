import Foundation

/// ごみの日と、溜まり具合の計算
struct PickupCalendar {
    enum Phase: Equatable {
        /// ごみの日を決めていない
        case unset
        case quiet(next: Date)
        /// 明日が収集日
        case eve
        /// 今日が収集日
        case today
    }

    /// 出したかどうかを、何日後まで聞くか。それより前のことは覚えていない
    private static let askDays = 3

    /// 収集がない期間と、家を空ける期間
    var off: [OffPeriod] = []
    var calendar: Calendar

    // MARK: - ごみの日

    func isPickup(_ bin: TrashBin, on day: Date) -> Bool {
        let day = calendar.startOfDay(for: day)
        guard bin.weekdays.contains(calendar.component(.weekday, from: day)), !off.contains(day) else { return false }
        // 「第1・第3」のような決め方では、第5週は収集がない
        return bin.weeks.isEmpty || bin.weeks.contains((calendar.component(.day, from: day) - 1) / 7 + 1)
    }

    private func pickup(_ bin: TrashBin, offsets: some Sequence<Int>, from day: Date) -> Date? {
        let start = calendar.startOfDay(for: day)
        for offset in offsets {
            if let day = calendar.date(byAdding: .day, value: offset, to: start), isPickup(bin, on: day) { return day }
        }
        return nil
    }

    /// `day` より後の、最初の収集日
    func next(_ bin: TrashBin, after day: Date) -> Date? { pickup(bin, offsets: 1...70, from: day) }

    // MARK: - 返事

    /// `pickup` の分は、もう聞かなくてよいか。出したか、出さないと答えた
    func isAnswered(_ bin: TrashBin, for pickup: Date) -> Bool {
        bin.answeredFor.map { $0 >= pickup } ?? false
    }

    /// `pickup` の分を、もう袋にまとめてあるか
    func isBagged(_ bin: TrashBin, for pickup: Date) -> Bool {
        bin.baggedFor.map { $0 >= pickup } ?? false
    }

    /// 過ぎたのに、出したかどうかをまだ聞けていない収集日。次の収集日が来たら、もう聞かない
    func missed(_ bin: TrashBin, now: Date) -> Date? {
        let today = calendar.startOfDay(for: now)
        guard !isPickup(bin, on: today), let last = pickup(bin, offsets: (1...Self.askDays).map { -$0 }, from: today),
              !isAnswered(bin, for: last) else { return nil }
        // ごみの日を決める前の分は聞かない
        return last > (bin.scheduledAt ?? .distantPast) ? last : nil
    }

    func phase(_ bin: TrashBin, now: Date) -> Phase {
        let today = calendar.startOfDay(for: now)
        if isPickup(bin, on: today), !isAnswered(bin, for: today) { return .today }
        guard let next = next(bin, after: today) else { return .unset }
        guard !isAnswered(bin, for: next) else { return self.next(bin, after: next).map { .quiet(next: $0) } ?? .unset }
        return calendar.dateComponents([.day], from: today, to: next).day == 1 ? .eve : .quiet(next: next)
    }

    /// 次に袋を出す収集日。今日まだ出していなければ今日
    func upcoming(_ bin: TrashBin, now: Date) -> Date {
        let today = calendar.startOfDay(for: now)
        switch phase(bin, now: now) {
        case .quiet(let next): return next
        case .eve: return next(bin, after: today) ?? today
        case .today, .unset: return today
        }
    }

    /// 日付を言わずに「出してきた」と答えたとき、どの収集日の分か
    func target(_ bin: TrashBin, now: Date) -> Date {
        let today = calendar.startOfDay(for: now)
        switch phase(bin, now: now) {
        case .today: return today
        case .eve: return missed(bin, now: now) ?? next(bin, after: today) ?? today
        case .quiet, .unset: return missed(bin, now: now) ?? today
        }
    }

    // MARK: - 溜まり具合

    /// 1 でいっぱい。1 を超えると、入れ物からあふれる。ごみは毎日ほぼ同じだけ出るので、時間に比例させる
    static func fill(_ bin: TrashBin, aways: [OffPeriod], now: Date) -> Double {
        filledDays(bin, aways: aways, now: now) / max(bin.fullDays, 0.25)
    }

    /// 空になってから、家にいた日数
    static func filledDays(_ bin: TrashBin, aways: [OffPeriod], now: Date) -> Double {
        max(0, now.timeIntervalSince(aways.shifted(bin.baggedAt ?? bin.emptiedAt, asOf: now))) / 86_400
    }
}
