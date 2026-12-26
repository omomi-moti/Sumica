import Foundation

/// 「あとでやる」の約束。時刻だけでなく、生活のどの区切りでやるかを決めておく
struct CleaningPromise: Codable, Equatable {
    enum Cue: String, Codable, CaseIterable {
        case lunch, home, bath, sleep

        var time: ClockTime {
            switch self {
            case .lunch: ClockTime(hour: 12, minute: 45)
            case .home: ClockTime(hour: 19)
            case .bath: ClockTime(hour: 21)
            case .sleep: ClockTime(hour: 23)
            }
        }
    }

    let kind: AreaKind
    let cue: Cue
    let date: Date

    /// まだ間に合う区切り
    static func cues(after now: Date, calendar: Calendar) -> [Cue] {
        Cue.allCases.filter { $0.time.date(on: now, calendar: calendar) > now.addingTimeInterval(10 * 60) }
    }
}
