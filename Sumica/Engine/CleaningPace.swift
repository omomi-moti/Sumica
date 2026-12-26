import Foundation

/// 掃除を始めてからの時間で、画面の部屋をどこまで綺麗にするかを決める。
/// 手がふさがっている間は何も押さなくてよいよう、進み具合は時間だけから決まる
enum CleaningPace {
    /// 道具が動く間隔の目安（秒）。長く空けると、見ている人には止まって見える
    private static let interval: TimeInterval = 10

    /// すっかり綺麗になるまでに、道具が動く回数。`bar` は曲の1小節の秒数
    static func strokesToClean(_ kind: AreaKind, bar: TimeInterval) -> Int {
        1 + Int((Tuning.cleaningDuration(for: kind) / gap(bar)).rounded())
    }

    /// ここまでに道具が動いた回数。はじめの1回だけ早く、あとは同じ間隔で、綺麗になったあとも続く
    static func strokeCount(at elapsed: TimeInterval, bar: TimeInterval) -> Int {
        elapsed < bar ? 0 : 1 + Int(elapsed / gap(bar))
    }

    /// 曲の小節の頭で動くよう、間隔を小節の倍数にそろえる
    private static func gap(_ bar: TimeInterval) -> TimeInterval { onBar(interval, bar) }

    /// いちばん近い小節の頭
    private static func onBar(_ time: TimeInterval, _ bar: TimeInterval) -> TimeInterval {
        time == 0 ? 0 : max(1, (time / bar).rounded()) * bar
    }

    /// 途中でやめたときに残す割合。短い掃除ほど多めに認め、少しでもやった日が無駄に見えないようにする
    static func kept(afterStrokes count: Int, of total: Int) -> Double {
        sqrt(Double(min(max(count, 0), total)) / Double(total))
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
