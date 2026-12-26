import Foundation
import Observation

/// 設定。値は `SettingsStore` が持ち、ここは画面に合わせて整えるだけ
@Observable
final class SettingsViewModel {
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let onTimeTravel: () -> Void
    @ObservationIgnored private let onReset: () -> Void

    init(settings: SettingsStore, clock: AppClock, onTimeTravel: @escaping () -> Void, onReset: @escaping () -> Void) {
        self.settings = settings
        self.clock = clock
        self.onTimeTravel = onTimeTravel
        self.onReset = onReset
    }

    var pace: Double {
        get { settings.pace }
        set { settings.pace = newValue }
    }

    var paceNote: String {
        let days = Tuning.halfLife(for: .desk) * settings.pace / 86_400
        return Copy.paceNote(days: days.formatted(.number.precision(.fractionLength(0...1))))
    }

    var music: MusicMood? {
        get { settings.music }
        set { settings.music = newValue }
    }

    var musicNote: String { Copy.musicNote(music ?? .at(hour: clock.hour), isAutomatic: music == nil) }

    /// 休んでいる間だけ、いつまでかを添える
    var awayNote: String? { settings.away(at: clock.realNow).map { Copy.awayUntil($0.until) } }

    func openTimeTravel() { onTimeTravel() }
    func reset() { onReset() }
}
