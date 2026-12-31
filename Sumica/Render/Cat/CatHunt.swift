import Foundation
import simd

/// 獲物をねらう猫の、次の一手。離れていれば追いかけ、届く所まで来たら身を低くしてから飛びつき、目の前なら前足を出す。
/// 動きの形は `CatMoves`、歩く道は `CatRoute` が決める
nonisolated struct CatHunt {
    enum Step: Equatable {
        /// その場で見ている
        case watch
        /// 体を向ける
        case face(Float)
        case run
        /// 身を低くして、お尻を振る
        case stalk
        case pounce
        case swipe
        /// 近すぎるので、下がる
        case dodge
    }

    /// 前足の届く距離と、ひと跳びで届く距離
    static let reach: Float = 0.38, leap: Float = 1.0
    /// 追いかけて止まる、獲物までの距離
    static let standoff: Float = 0.68
    /// 掃除の道具には、これより近づかない。道具の幅と、猫の胸から先の分
    static let clearance: Float = 0.42

    /// ねらいを定めた。次は飛びつく
    private var isCoiled = false
    private var swipes = 0
    /// 同じ所にいる獲物を捕まえた回数。飽きると、動くまで見ているだけになる
    private var catches = 0
    private var caughtAt: SIMD2<Float>?

    /// `isOpen` は、獲物と同じ高さにいて、間を遮る物がないか。
    /// `isSafe` は、ぶつかってもよい獲物か。掃除の道具には、近づきすぎない
    mutating func next(from place: SIMD2<Float>, yaw: Float, prey: SIMD2<Float>, isOpen: Bool = true, isSafe: Bool) -> Step {
        if let caughtAt, simd_distance(caughtAt, prey) > 0.25 { (self.caughtAt, catches) = (nil, 0) }
        let way = prey - place, far = simd_length(way)
        if !isSafe, far < Self.clearance {
            isCoiled = false
            return .dodge
        }
        if far > Self.leap || !isOpen {
            isCoiled = false
            return .run
        }
        let off = PetMotion.wrapped(atan2(way.x, way.y) - yaw)
        // 真下にいる獲物には、向きを変えようがない。動き続ける道具には、だいたい向いていればよい
        if abs(off) > (isSafe ? 0.45 : 0.75), far > 0.10 { return .face(yaw + off) }
        if catches >= 3 { return .watch }
        if far < (isSafe ? Self.reach : Self.clearance + 0.12), swipes < 3 {
            isCoiled = false
            swipes += 1
            return .swipe
        }
        if !isCoiled {
            isCoiled = true
            return .stalk
        }
        (isCoiled, swipes) = (false, 0)
        return .pounce
    }

    /// 捕まえた
    mutating func catchPrey(at prey: SIMD2<Float>) {
        catches += 1
        caughtAt = prey
    }
}
