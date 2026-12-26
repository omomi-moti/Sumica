import Foundation

/// 掃除中の曲の雰囲気。テンポも楽器も和音も、それぞれ別の曲として作る
nonisolated enum MusicMood: String, CaseIterable, Sendable {
    /// ギターのつまびきと鉄琴
    case morning
    /// ピアノとドラムのはずむ曲
    case day
    /// ボサノバ
    case evening
    /// ブラシとビブラフォンの静かなジャズ
    case night

    /// 時刻に合う曲。`hour` は 0 以上 24 未満
    static func at(hour: Double) -> MusicMood {
        switch hour {
        case 5..<10: .morning
        case 10..<16: .day
        case 16..<19: .evening
        default: .night
        }
    }

    var beatsPerMinute: Double {
        switch self {
        case .morning: 100
        case .day: 116
        case .evening: 126
        case .night: 76
        }
    }

    var secondsPerBeat: TimeInterval { 60 / beatsPerMinute }
    /// 1小節は4拍
    var secondsPerBar: TimeInterval { secondsPerBeat * 4 }
}
