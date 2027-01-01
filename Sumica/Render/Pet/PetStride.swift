import Foundation
import simd

/// 4本足の歩き。着いている足は床の上の1点から動かさず、上げた足だけを次に着く所へ運ぶ。
/// ゆっくりなら左後ろ・左前・右後ろ・右前の順に4拍、急ぐほど対角の2本がそろう
nonisolated struct PetStride {
    private struct Foot {
        /// 床の上の位置。上げている間は、上げたときの位置
        var from: SIMD3<Float>
        var at: SIMD3<Float>
        var isUp = false
        /// 上げてからの進み具合
        var swing: Float = 0
    }

    private let stand: PetPose, size: Float
    private var feet: [Foot]
    private var phase: Float
    /// 走りに近いほど 1
    private var haste: Float = 0
    private var pace: Float = 0

    /// `pose` のまま歩き始める
    init(from pose: PetPose, stand: PetPose, size: Float, place: SIMD3<Float>, yaw: Float, turning: Float) {
        (self.stand, self.size) = (stand, size)
        let spin = simd_quatf(angle: yaw, axis: [0, 1, 0])
        feet = pose.feet.map { foot in
            let at = place + spin.act(foot.at * size)
            return Foot(from: at, at: at)
        }
        // 曲がる側の後ろ足から出す
        phase = turning < 0 ? 0.5 : 0
    }

    /// 足ごとの、ひと回りの中での遅れ。左前・右前・左後ろ・右後ろ
    private var delays: [Float] { [0.75 - 0.25 * haste, 0.25 - 0.25 * haste, 0, 0.5] }
    /// ひと回りのうち、足を上げている割合
    private var airTime: Float { 0.34 + 0.12 * haste }

    /// どの足も、立ち姿の位置に戻っているか
    func isSettled(place: SIMD3<Float>, yaw: Float) -> Bool {
        let spin = simd_quatf(angle: yaw, axis: [0, 1, 0])
        return feet.indices.allSatisfy { !feet[$0].isUp && simd_distance(feet[$0].at, place + spin.act(stand.feet[$0].at * size)) < 0.022 * size }
    }

    /// `speed` は前へ進む速さ、`turning` は左へ曲がる速さ。体を動かした後に呼ぶ
    mutating func tick(_ dt: Float, place: SIMD3<Float>, yaw: Float, speed: Float, turning: Float) {
        let quick = speed / size, ease = 1 - exp(-dt * 6)
        haste += (min(max((quick - 0.65) / 0.45, 0), 1) - haste) * ease
        pace += (min(quick / 0.35 + abs(turning) * 0.25, 1) - pace) * ease
        let rate = 1.25 + 1.15 * min(quick, 1.6) + 0.12 * min(abs(turning), 3)
        phase += dt * rate
        let air = airTime
        for i in feet.indices {
            let p = phase + delays[i], own = p - p.rounded(.down)
            let isUp = own < air
            if isUp, !feet[i].isUp {
                // 着く所がほとんど変わらないなら、上げない
                guard simd_distance(landing(i, 1, place, yaw, speed, turning, rate), feet[i].at) > 0.012 * size, own < air * 0.5 else { continue }
                (feet[i].from, feet[i].isUp) = (feet[i].at, true)
            }
            guard feet[i].isUp else { continue }
            feet[i].swing = isUp ? own / air : 1
            let s = feet[i].swing, goal = landing(i, 1 - s, place, yaw, speed, turning, rate), move = s * s * (3 - 2 * s)
            let lift = (0.020 + 0.012 * haste + 0.05 * min(simd_distance(feet[i].from, goal), 0.3)) * size
            feet[i].at = feet[i].from + (goal - feet[i].from) * move
            // さっと上げて、そっと下ろす
            feet[i].at.y += lift * sin(.pi * pow(s, 0.8))
            if !isUp { (feet[i].isUp, feet[i].swing, feet[i].at) = (false, 0, goal) }
        }
    }

    /// 足が着く所。体が真上を通り過ぎるまでの半分だけ先を見る
    private func landing(_ i: Int, _ left: Float, _ place: SIMD3<Float>, _ yaw: Float, _ speed: Float, _ turning: Float, _ rate: Float) -> SIMD3<Float> {
        let time = (left * airTime + (1 - airTime) / 2) / rate, middle = yaw + turning * time / 2
        let ahead = place + SIMD3(sin(middle), 0, cos(middle)) * speed * time
        // 後ろ足は腰より前寄りに着く。後ろへ残しすぎると、ももが引き伸ばされる
        let foot = stand.feet[i].at + [0, 0, i < 2 ? 0 : 0.022 * pace]
        return ahead + simd_quatf(angle: yaw + turning * time, axis: [0, 1, 0]).act(foot * size)
    }

    /// 歩いている姿勢
    func pose(place: SIMD3<Float>, yaw: Float, turning: Float) -> PetPose {
        var pose = stand
        let spin = simd_quatf(angle: -yaw, axis: [0, 1, 0]), beat = 2 * .pi * phase
        for i in 0..<4 {
            let at = spin.act(feet[i].at - place) / size, reach = at.z - stand.feet[i].at.z, isFront = i < 2
            pose.feet[i].at = at
            // 前に着いた足はかかとが後ろへ、蹴り出す足はかかとが前へ倒れる
            pose.feet[i].heel += reach * (isFront ? 3.0 : 4.2)
            guard feet[i].isUp else { continue }
            let arc = sin(.pi * feet[i].swing)
            pose.feet[i].heel += arc * (isFront ? -0.95 : 0.35)
            pose.feet[i].toe = arc * (isFront ? -0.9 : -0.6)
        }
        // 後ろ足が着くたびに腰が沈み、着いた側へ寄る。胸は腰と逆へひねる
        let side = sin(beat - 2.2), dip = cos(2 * beat - 2.4)
        pose.hip.y += pace * (0.0035 * dip * (1 + haste) - 0.010 - 0.006 * haste)
        pose.hip.x += pace * 0.006 * side
        pose.pelvis += pace * SIMD3(0.025 * dip, 0.075 * side, -0.055 * side)
        pose.loin += pace * SIMD3(-0.02 * dip, -0.075 * side, 0.03 * side)
        pose.ribs += pace * SIMD3(-0.02 * dip, -0.050 * side, 0.03 * side)
        pose.chest += pace * SIMD3(-0.05, 0.055 * side, 0)
        pose.neck.x += pace * (-0.20 + 0.03 * dip)
        // 曲がるときは、頭が先に向き、背骨がしなって腰がついていく
        let bend = min(max(turning * 0.11, -0.26), 0.26)
        pose.pelvis.y -= bend * 1.1
        pose.loin.y += bend
        pose.ribs.y += bend
        pose.chest.y += bend * 0.6
        pose.neck.y += bend * 0.6
        pose.head.y += min(max(turning * 0.28, -0.7), 0.7)
        pose.head.x += pace * 0.02 * dip
        pose.tailRoot += pace * SIMD2(0.35, 0.10 * side - bend)
        pose.tailTip += pace * SIMD2(0.10, 0.22 * sin(beat - 3.4) - bend)
        return pose
    }
}
