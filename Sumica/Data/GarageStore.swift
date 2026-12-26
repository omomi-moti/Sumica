import Foundation
import Observation

/// ごみの記録と、ごみの日。変更はすべてここを通す
@Observable
final class GarageStore {
    private(set) var record: GarageRecord

    /// 記録が変わった。通知を組み直すために使う
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored var onSaveFailed: () -> Void = {}

    @ObservationIgnored private let repository: any GarageRepository
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock
    /// 時間を進める前の記録
    @ObservationIgnored private var present: [TrashBin]?

    /// 記録を読めないときは投げる。初期値から始めると、次の保存で元の記録を消してしまう
    init(repository: any GarageRepository, settings: SettingsStore, clock: AppClock) throws {
        self.repository = repository
        self.settings = settings
        self.clock = clock
        let saved = try repository.load()
        record = (saved ?? Self.initial(now: clock.realNow)).withoutFuture(now: clock.realNow)
        if record != saved { try repository.save(record) }
        clock.onTravel { [weak self] in self?.present = self?.record.bins } arrive: { [weak self] in self?.returnToPresent() }
    }

    /// 最初から全部並べると、設定が重くなる
    private static func initial(now: Date) -> GarageRecord { GarageRecord(bins: [TrashBin(.burnable, now: now)]) }

    // MARK: - 保存

    func update(_ edit: (inout GarageRecord) -> Void) {
        // 書き換える間も `record` を読めるよう、写しを直してから入れ替える
        var next = record
        edit(&next)
        record = next
        save()
    }

    func save() {
        do {
            try repository.save(present.map(record.returned) ?? record)
        } catch {
            onSaveFailed()
        }
        onChange()
    }

    func reset() { update { $0 = Self.initial(now: clock.realNow) } }

    /// 未来で付けた記録は、今に持ち帰らない
    private func returnToPresent() {
        guard let present else { return }
        self.present = nil
        update { $0 = $0.returned(to: present) }
    }

    // MARK: - 読む

    var bins: [TrashBin] { record.bins }
    func bin(_ kind: TrashKind) -> TrashBin? { bins.first { $0.kind == kind } }
    /// 収集がない期間も、家を空けている期間も、ごみの日として扱わない
    var calendar: PickupCalendar { PickupCalendar(off: record.closures + settings.aways, calendar: .current) }

    func fill(_ kind: TrashKind) -> Double { bin(kind).map { PickupCalendar.fill($0, aways: settings.aways, now: clock.now) } ?? 0 }
    func phase(_ kind: TrashKind) -> PickupCalendar.Phase { bin(kind).map { calendar.phase($0, now: clock.now) } ?? .unset }
    func pickups(on day: Date) -> [TrashKind] { bins.filter { calendar.isPickup($0, on: day) }.map(\.kind) }
    func next(_ kind: TrashKind, after day: Date) -> Date? { bin(kind).flatMap { calendar.next($0, after: day) } }

    /// 今日のうちに出せるもの、明日の朝に出すもの
    var dueToday: [TrashKind] { bins.map(\.kind).filter { phase($0) == .today } }
    var dueTomorrow: [TrashKind] { bins.map(\.kind).filter { phase($0) == .eve } }
    var hasPickupDays: Bool { bins.contains { !$0.weekdays.isEmpty } }

    /// 過ぎた収集日のうち、出したかどうかをまだ聞けていない、いちばん新しい日の分
    var missed: (date: Date, kinds: [TrashKind])? {
        let dates = bins.compactMap { bin in calendar.missed(bin, now: clock.now).map { (kind: bin.kind, date: $0) } }
        guard let latest = dates.map(\.date).max() else { return nil }
        return (latest, dates.filter { $0.date == latest }.map(\.kind))
    }

    /// `pickup` の分に、まだ返事をしていない
    func isOpen(_ kind: TrashKind, for pickup: Date) -> Bool { bin(kind).map { !calendar.isAnswered($0, for: pickup) } ?? false }

    /// 次に出す分を、もうまとめてあるか
    func isBagged(_ kind: TrashKind) -> Bool {
        guard let bin = bin(kind) else { return false }
        return calendar.isBagged(bin, for: calendar.upcoming(bin, now: clock.now))
    }

    // MARK: - 記録する

    private func update(_ kinds: [TrashKind], _ edit: (inout TrashBin) -> Void) {
        update { for i in $0.bins.indices where kinds.contains($0.bins[i].kind) { edit(&$0.bins[i]) } }
    }

    /// 袋にまとめた。入れ物は空になり、ここからまた溜まり始める
    func bag(_ kinds: [TrashKind], for pickup: Date? = nil) {
        let now = clock.now
        update(kinds) {
            let pickup = pickup ?? calendar.upcoming($0, now: now)
            guard !calendar.isBagged($0, for: pickup) else { return }
            ($0.baggedAt, $0.baggedFor) = (now, pickup)
        }
    }

    func unbag(_ kinds: [TrashKind]) { update(kinds) { ($0.baggedAt, $0.baggedFor) = (nil, nil) } }

    /// 出してきた。`pickup` はどの収集日の分か。分からなければ、いま聞いている分とみなす
    func takeOut(_ kinds: [TrashKind], for pickup: Date? = nil) {
        let now = clock.now, today = Calendar.current.startOfDay(for: now), deadline = record.deadline
        update(kinds) {
            let pickup = pickup ?? calendar.target($0, now: now)
            // 過ぎた分は、その日の締め切りまでに出したとみなす
            let takenAt = pickup < today ? deadline.date(on: pickup, calendar: .current) : now
            // 次の回に向けてまとめた袋は、そのまま残す
            if pickup < today, let baggedFor = $0.baggedFor, baggedFor > pickup {
                $0.emptiedAt = max($0.emptiedAt, takenAt)
            } else {
                $0.emptiedAt = min($0.baggedAt ?? takenAt, takenAt)
                ($0.baggedAt, $0.baggedFor) = (nil, nil)
            }
            $0.takenOutAt = takenAt
            $0.answeredFor = max(pickup, $0.answeredFor ?? pickup)
        }
    }

    /// 出していない、または今回は出さない。まとめてあった袋は、次の回に出す
    func skip(_ kinds: [TrashKind], for pickup: Date? = nil) {
        let now = clock.now
        update(kinds) {
            let pickup = pickup ?? calendar.target($0, now: now)
            if $0.baggedAt != nil { $0.baggedFor = max(calendar.next($0, after: pickup) ?? pickup, $0.baggedFor ?? pickup) }
            $0.answeredFor = max(pickup, $0.answeredFor ?? pickup)
        }
    }

    /// 押し間違いを取り消す
    func restore(_ old: [TrashBin]) {
        update { $0.bins = $0.bins.map { bin in old.first { $0.kind == bin.kind } ?? bin } }
    }

    /// 実物とずれているとき、この家の溜まる早さに合わせ直す。`fill` は実物の量で、1 がいっぱい
    func correct(_ kind: TrashKind, to fill: Double) {
        let now = clock.now
        update([kind]) { $0.fullDays = min(max(PickupCalendar.filledDays($0, aways: settings.aways, now: now) / fill, 0.5), 180) }
    }

    /// 出してから、まだ1日も経っていない。量を直すには早い
    func isFresh(_ kind: TrashKind) -> Bool {
        bin(kind).map { PickupCalendar.filledDays($0, aways: settings.aways, now: clock.now) < 1 } ?? true
    }

    // MARK: - ごみの日を決める

    func setUsed(_ kind: TrashKind, _ isUsed: Bool) {
        guard isUsed != (bin(kind) != nil) else { return }
        let now = clock.now
        update {
            if isUsed { $0.bins.append(TrashBin(kind, now: now)) } else { $0.bins.removeAll { $0.kind == kind } }
            $0.bins = TrashKind.allCases.compactMap { [bins = $0.bins] kind in bins.first { $0.kind == kind } }
        }
    }

    func toggleWeekday(_ day: Int, for kind: TrashKind) { schedule(kind) { $0.weekdays.formSymmetricDifference([day]) } }
    func setWeeks(_ weeks: Set<Int>, for kind: TrashKind) { schedule(kind) { $0.weeks = weeks } }

    private func schedule(_ kind: TrashKind, _ edit: (inout TrashBin) -> Void) {
        let now = clock.realNow
        update([kind]) {
            edit(&$0)
            $0.scheduledAt = now
        }
    }

    // MARK: - 収集がない期間

    func addClosure(_ closure: OffPeriod) { update { $0.closures = ($0.closures + [closure]).sorted { $0.from < $1.from } } }
    func removeClosure(_ closure: OffPeriod) { update { $0.closures.removeAll { $0 == closure } } }
}

private extension GarageRecord {
    /// 時間を進めている間の変更のうち、ごみの日と通知の決めごとだけを残して、進める前に戻す
    func returned(to present: [TrashBin]) -> GarageRecord {
        var next = self
        next.bins = bins.map { bin in
            guard var old = present.first(where: { $0.kind == bin.kind }) else { return bin }
            (old.weekdays, old.weeks, old.scheduledAt) = (bin.weekdays, bin.weeks, bin.scheduledAt)
            return old
        }
        return next
    }

    /// 端末の時計を戻したときは、未来の日時が残っている
    func withoutFuture(now: Date) -> GarageRecord {
        var next = self
        for i in next.bins.indices {
            next.bins[i].emptiedAt = min(next.bins[i].emptiedAt, now)
            if let date = next.bins[i].baggedAt, date > now { (next.bins[i].baggedAt, next.bins[i].baggedFor) = (nil, nil) }
            if let date = next.bins[i].takenOutAt, date > now { next.bins[i].takenOutAt = nil }
        }
        return next
    }
}
