import Foundation
import Observation

/// 時間を進めて、未来の部屋を見る
@Observable
final class TimeTravelViewModel {
    static let limit = 14.0

    private(set) var days = 0.0
    @ObservationIgnored var onClose: () -> Void = {}
    @ObservationIgnored private let clock: AppClock

    init(clock: AppClock) { self.clock = clock }

    var title: String { clock.momentLabel }
    var now: Date { clock.now }

    func begin() { days = clock.offset / 86_400 }

    func set(_ value: Double) {
        days = min(max(value, 0), Self.limit)
        clock.travel(to: days * 86_400)
    }

    func returnToNow() {
        days = 0
        clock.returnToNow()
        onClose()
    }

    func close() { onClose() }
}

extension AppClock {
    /// いま見ているのがいつの部屋か
    var momentLabel: String {
        let calendar = Calendar.current
        let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: realNow), to: calendar.startOfDay(for: now)).day ?? 0
        return Copy.moment(daysAhead: distance, hour: hour, isNow: offset < 1_800)
    }
}
