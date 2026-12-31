import Foundation
import Observation

/// 端末ごとの設定。1つずつ独立した値なので `UserDefaults` に置く
@Observable
final class SettingsStore {
    var pace: Double { didSet { save(pace, .pace) } }
    /// 朝の掃除の通知
    var isNotificationOn: Bool { didSet { save(isNotificationOn, .notificationOn) } }
    var notificationTime: ClockTime {
        didSet {
            save(notificationTime.hour, .notificationHour)
            save(notificationTime.minute, .notificationMinute)
        }
    }
    /// 家を空ける期間。過ぎた分も、汚れとごみを止めて数えるために残す
    private(set) var aways: [OffPeriod] { didSet { save((try? JSONEncoder().encode(aways)) ?? Data(), .aways) } }
    var isMuted: Bool { didSet { save(isMuted, .songMuted) } }
    /// 掃除中の曲。nil なら時間に合わせる
    var music: MusicMood? { didSet { save(music?.rawValue ?? "", .music) } }
    /// 部屋にいる猫の柄
    var cat: CatKind { didSet { save(cat.rawValue, .cat) } }

    /// 通知を組み直すために使う
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    private enum Key: String { case pace, notificationOn, notificationHour, notificationMinute, songMuted, music, aways, cat }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.pace.rawValue: Tuning.defaultPaceMultiplier, Key.notificationHour.rawValue: 8])
        pace = defaults.double(forKey: Key.pace.rawValue)
        isNotificationOn = defaults.bool(forKey: Key.notificationOn.rawValue)
        notificationTime = ClockTime(hour: defaults.integer(forKey: Key.notificationHour.rawValue), minute: defaults.integer(forKey: Key.notificationMinute.rawValue))
        aways = defaults.data(forKey: Key.aways.rawValue).flatMap { try? JSONDecoder().decode([OffPeriod].self, from: $0) } ?? []
        isMuted = defaults.bool(forKey: Key.songMuted.rawValue)
        music = defaults.string(forKey: Key.music.rawValue).flatMap(MusicMood.init)
        cat = defaults.string(forKey: Key.cat.rawValue).flatMap(CatKind.init) ?? .grayWhite
    }

    // MARK: - しばらく休む

    func away(at now: Date) -> OffPeriod? { aways.first { $0.contains(now) } }

    /// `until` になるまで休む。もう休んでいれば、終わりだけを変える
    func startAway(until: Date, now: Date) {
        guard until > now else { return }
        if let i = aways.firstIndex(where: { $0.contains(now) }) { aways[i].until = until } else { aways.append(OffPeriod(from: now, until: until)) }
    }

    func endAway(now: Date) {
        guard let i = aways.firstIndex(where: { $0.contains(now) }) else { return }
        aways[i].until = now
    }

    func clearAways() { aways = [] }

    private func save(_ value: Any, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
        // 曲と猫は、通知の中身に関わらない
        if key != .songMuted, key != .music, key != .cat { onChange() }
    }
}
