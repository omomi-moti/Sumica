import Foundation
import Observation

/// 旅行などで家を空ける間、汚れもごみも通知も止める。期間は `SettingsStore` が持つ
@Observable
final class AwayViewModel {
    /// 休む最後の日
    var lastDay: Date
    /// 選べる最初の日
    let today: Date

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock

    init(settings: SettingsStore, clock: AppClock) {
        self.settings = settings
        self.clock = clock
        today = Calendar.current.startOfDay(for: clock.realNow)
        lastDay = settings.away(at: clock.realNow).map { $0.until.addingTimeInterval(-1) }
            ?? Calendar.current.date(byAdding: .day, value: 2, to: today) ?? today
    }

    var isAway: Bool { settings.away(at: clock.realNow) != nil }

    func start() {
        guard let until = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: lastDay)) else { return }
        clock.returnToNow()
        settings.startAway(until: until, now: clock.realNow)
    }

    func end() {
        clock.returnToNow()
        settings.endAway(now: clock.realNow)
    }
}
