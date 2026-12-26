import Foundation

/// 掃除を始めてからの時間で、画面の部屋をどこまで綺麗にするかを決める。
/// 手がふさがっている間は何も押さなくてよいよう、進み具合は時間だけから決まる
enum CleaningPace {
    /// モップが動く時刻（秒）。はじめは早く、だんだんゆっくり。実際には曲の小節の頭にそろえて動かす
    static let strokes: [TimeInterval] = [2.5, 7.5, 15, 25, 40, 55, 75, 95, 125, 155, 195, 240]

    /// 時間だけで綺麗になる上限。残りは「終わった」を押す瞬間のために取っておく
    static let limit = 0.7

    /// `bar` は曲の1小節の秒数
    static func strokeCount(at elapsed: TimeInterval, bar: TimeInterval) -> Int {
        strokes.count { onBar($0, bar) <= elapsed }
    }

    /// いちばん近い小節の頭
    private static func onBar(_ time: TimeInterval, _ bar: TimeInterval) -> TimeInterval {
        time == 0 ? 0 : max(1, (time / bar).rounded()) * bar
    }

    /// 途中でやめたときに残す割合。短い掃除ほど多めに認め、少しでもやった日が無駄に見えないようにする
    static func kept(afterStrokes count: Int) -> Double {
        limit * sqrt(Double(min(max(count, 0), strokes.count)) / Double(strokes.count))
    }

    /// 曲の5つの重なり（和音・リズム・低音・彩り・旋律）の大きさ。1分たたないうちに旋律までそろう。
    /// 長い掃除でも飽きないよう、そろったあとは出入りさせる
    static func layerGains(at elapsed: TimeInterval, bar: TimeInterval) -> [Float] {
        let entrances: [TimeInterval] = [0, 0, 10, 20, 35]
        var gains = entrances.map { Float(elapsed >= onBar($0, bar) ? 1 : 0) }
        let settled = onBar(160, bar)
        guard elapsed >= settled else { return gains }
        switch Int((elapsed - settled) / onBar(40, bar)) % 4 {
        case 0: gains[4] = 0
        case 1: gains[1] = 0.4
        case 2: gains[3] = 0
        default: break
        }
        return gains
    }
}
