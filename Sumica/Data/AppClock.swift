import Foundation
import Observation

/// アプリの「今」。時間を進めている間は、その分だけ先の時刻を返す。
/// 記録を持つ Store は時刻をすべてここから受け取るので、テストでは止めた時計に差し替えられる
@Observable
final class AppClock {
    /// 進めた秒数。保存しない
    private(set) var offset: TimeInterval = 0

    @ObservationIgnored private let real: () -> Date
    @ObservationIgnored private var travelers: [(depart: () -> Void, arrive: () -> Void)] = []

    init(real: @escaping () -> Date = { Date() }) { self.real = real }

    /// 時間を進めていても変わらない、本当の今
    var realNow: Date { real() }
    var now: Date { realNow.addingTimeInterval(offset) }
    var isTraveling: Bool { offset > 0 }

    var hour: Double {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }

    /// 時間を進める直前と、今に戻った直後に呼ぶ。登録した順に呼ぶ
    func onTravel(depart: @escaping () -> Void = {}, arrive: @escaping () -> Void) {
        travelers.append((depart, arrive))
    }

    func travel(to next: TimeInterval) {
        guard next > 0 else { return returnToNow() }
        if !isTraveling { travelers.forEach { $0.depart() } }
        offset = next
    }

    func returnToNow() {
        guard isTraveling else { return }
        offset = 0
        travelers.forEach { $0.arrive() }
    }
}
