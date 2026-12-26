import Foundation
import Observation

/// ごみの日と、その通知。値は `GarageStore` が持つ
@Observable
final class PickupDaysViewModel {
    @ObservationIgnored private let garage: GarageStore
    @ObservationIgnored private let notifications: NotificationService

    init(garage: GarageStore, notifications: NotificationService) {
        self.garage = garage
        self.notifications = notifications
    }

    func bin(_ kind: TrashKind) -> TrashBin? { garage.bin(kind) }
    func setUsed(_ kind: TrashKind, _ isUsed: Bool) { garage.setUsed(kind, isUsed) }
    func toggle(_ day: Int, for kind: TrashKind) { garage.toggleWeekday(day, for: kind) }
    func setWeeks(_ weeks: Set<Int>, for kind: TrashKind) { garage.setWeeks(weeks, for: kind) }

    // MARK: - 収集がない期間

    var closures: [OffPeriod] { garage.record.closures.filter { $0.until > Date() } }
    func removeClosure(_ closure: OffPeriod) { garage.removeClosure(closure) }

    /// はじめの日と終わりの日。終わりの日も収集はない
    func addClosure(from first: Date, to last: Date) {
        let calendar = Calendar.current, from = calendar.startOfDay(for: first)
        guard let until = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(first, last))) else { return }
        garage.addClosure(OffPeriod(from: from, until: until))
    }

    /// 年の暮れに開いたら、年末年始を仮に入れておく。日付は自治体で違うので、本人に直してもらう
    static func suggestedClosure(now: Date, calendar: Calendar) -> (first: Date, last: Date) {
        let parts = calendar.dateComponents([.year, .month], from: now)
        guard let year = parts.year, let month = parts.month, month >= 11,
              let first = calendar.date(from: DateComponents(year: year, month: 12, day: 31)),
              let last = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 3)) else { return (now, now) }
        return (first, last)
    }

    // MARK: - 通知

    var isEveOn: Bool {
        get { garage.record.isEveOn }
        set { Task { await notifications.setPickup(eve: newValue) } }
    }
    var isMorningOn: Bool {
        get { garage.record.isMorningOn }
        set { Task { await notifications.setPickup(morning: newValue) } }
    }
    var isNotificationDenied: Bool { notifications.isDenied }

    var eveTime: Date {
        get { garage.record.eveTime.pickerDate }
        set { garage.update { $0.eveTime = ClockTime(newValue, calendar: .current) } }
    }
    var morningTime: Date {
        get { garage.record.morningTime.pickerDate }
        set { garage.update { $0.morningTime = ClockTime(newValue, calendar: .current) } }
    }
    var deadline: Date {
        get { garage.record.deadline.pickerDate }
        set { garage.update { $0.deadline = ClockTime(newValue, calendar: .current) } }
    }
    var isMorningTooLate: Bool { morningTime >= deadline }
}

extension ClockTime {
    /// `DatePicker` に渡すための日時。使うのは時と分だけで、日付に意味はない
    var pickerDate: Date { date(on: Calendar.current.startOfDay(for: Date()), calendar: .current) }
}
