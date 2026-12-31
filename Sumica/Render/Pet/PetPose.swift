import Foundation
import simd

/// 四つ足の姿勢。背骨と頭は曲げ具合、足は床の上の位置で持つ。
/// 脚の曲がりは足先の位置から解くので、姿勢を混ぜても足が床を滑らない。
/// 角度はラジアンで、x が上向き、y が左向き（+x の側）、z が +x の側を上げる傾き
nonisolated struct PetPose {
    struct Foot {
        /// 足の指の付け根が着く所
        var at: SIMD3<Float>
        /// かかとの倒れ具合。0 で立ち、π/2 で床に寝る
        var heel: Float
        /// つま先の上げ下げ
        var toe: Float = 0
        /// 足先の開き
        var turn: Float = 0
        /// ひじ・ひざの向く先
        var bend: SIMD3<Float>
    }

    /// 腰の位置と傾き
    var hip = SIMD3<Float>.zero
    var pelvis = SIMD3<Float>.zero
    // 背骨は、手前の骨からの曲がり
    var loin = SIMD3<Float>.zero, ribs = SIMD3<Float>.zero, chest = SIMD3<Float>.zero, neck = SIMD3<Float>.zero
    /// 頭だけは、体がどう傾いても向きを保てるよう、足元から見た向き
    var head = SIMD3<Float>.zero
    /// 尻尾の付け根と先の向き。x は高さ、y は横への回り込み（どちらも足元から見た向き）
    var tailRoot = SIMD2<Float>.zero, tailTip = SIMD2<Float>.zero
    /// 左前・右前・左後ろ・右後ろ
    var feet: [Foot]
    /// 耳の倒れ具合。前へ向くと負
    var ears = SIMD2<Float>.zero
    /// まぶた。0 で開き、1 で閉じる
    var lid: Float = 0

    /// 値を1列に並べて扱う。混ぜる・なめらかに追う、をどの項目にも同じようにかけるため
    var values: [Float] {
        get {
            var v: [Float] = []
            v.reserveCapacity(64)
            for s in [hip, pelvis, loin, ribs, chest, neck, head] { v += [s.x, s.y, s.z] }
            v += [tailRoot.x, tailRoot.y, tailTip.x, tailTip.y]
            for f in feet { v += [f.at.x, f.at.y, f.at.z, f.heel, f.toe, f.turn, f.bend.x, f.bend.y, f.bend.z] }
            v += [ears.x, ears.y, lid]
            return v
        }
        set {
            func triple(_ i: Int) -> SIMD3<Float> { [newValue[i], newValue[i + 1], newValue[i + 2]] }
            (hip, pelvis, loin, ribs) = (triple(0), triple(3), triple(6), triple(9))
            (chest, neck, head) = (triple(12), triple(15), triple(18))
            tailRoot = [newValue[21], newValue[22]]
            tailTip = [newValue[23], newValue[24]]
            for i in 0..<4 {
                let k = 25 + i * 9
                feet[i] = Foot(at: triple(k), heel: newValue[k + 3], toe: newValue[k + 4], turn: newValue[k + 5], bend: triple(k + 6))
            }
            ears = [newValue[61], newValue[62]]
            lid = newValue[63]
        }
    }

    /// `values` の並びで、床の上の足の位置と向きにあたる所か
    static func isFootPlace(_ i: Int) -> Bool { i >= 25 && i < 61 && ((i - 25) % 9 < 3 || (i - 25) % 9 == 5) }

    func mixed(_ other: PetPose, _ t: Float) -> PetPose {
        var result = self
        result.values = zip(values, other.values).map { $0 + ($1 - $0) * t }
        return result
    }
}

/// 姿勢から求めた、骨ごとの位置と向き
nonisolated struct PetFrame {
    private typealias Bones = PetPlan.Bones

    private(set) var positions: [SIMD3<Float>]
    private(set) var turns = [simd_quatf](repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: PetPlan.Bones.count)

    /// 上向き・左向き・傾きをかけた回転
    static func turn(_ a: SIMD3<Float>) -> simd_quatf {
        simd_quatf(angle: a.y, axis: [0, 1, 0]) * simd_quatf(angle: -a.x, axis: [1, 0, 0]) * simd_quatf(angle: a.z, axis: [0, 0, 1])
    }

    init(_ pose: PetPose, _ plan: PetPlan) {
        let rest = plan.rest
        positions = rest
        positions[Bones.pelvis] = pose.hip
        turns[Bones.pelvis] = Self.turn(pose.pelvis)
        for (bone, bend) in [(Bones.loin, pose.loin), (Bones.ribs, pose.ribs), (Bones.chest, pose.chest), (Bones.neck, pose.neck)] {
            hang(bone, rest)
            turns[bone] = turns[bone - 1] * Self.turn(bend)
        }
        hang(Bones.head, rest)
        turns[Bones.head] = Self.turn(pose.head)
        for (bone, side, fold) in [(Bones.leftEar, Float(1), pose.ears.x), (Bones.rightEar, -1, pose.ears.y)] {
            hang(bone, rest)
            turns[bone] = turns[Bones.head] * simd_quatf(angle: side * fold * 0.8, axis: [0, 1, 0]) * simd_quatf(angle: -side * fold * 0.7, axis: [0, 0, 1])
        }

        for i in 0..<Bones.tailCount {
            let bone = Bones.tail + i, t = Float(i) / Float(Bones.tailCount - 1)
            hang(bone, rest)
            let aim = simd_mix(pose.tailRoot, pose.tailTip, SIMD2(repeating: t * t * (3 - 2 * t) * 0.5 + t * 0.5))
            // 床にもぐらない
            let length = simd_distance(rest[Bones.tail], rest[Bones.tail + 1]), low = asin(min(max((plan.tailRadius - positions[bone].y) / length, -1), 0.6))
            turns[bone] = simd_quatf(angle: aim.y, axis: [0, 1, 0]) * simd_quatf(angle: max(aim.x, low), axis: [1, 0, 0])
        }
        for limb in 0..<4 { bend(limb, pose.feet[limb], rest) }
    }

    /// 親の骨にぶら下げる
    private mutating func hang(_ bone: Int, _ rest: [SIMD3<Float>]) {
        let parent = Bones.parents[bone]
        positions[bone] = positions[parent] + turns[parent].act(rest[bone] - rest[parent])
    }

    /// 骨の向きと、関節の曲がる面をそろえる回転
    private static func frame(_ along: SIMD3<Float>, _ side: SIMD3<Float>) -> simd_quatf {
        let z = simd_normalize(along), x = simd_normalize(side - z * simd_dot(side, z))
        return simd_quatf(simd_float3x3(x, simd_cross(z, x), z))
    }

    private mutating func bend(_ limb: Int, _ foot: PetPose.Foot, _ rest: [SIMD3<Float>]) {
        let joints = (0..<4).map { Bones.leg(limb, $0) }, root = rest[joints[0]], middle = rest[joints[1]], ankle = rest[joints[2]], toe = rest[joints[3]]
        hang(joints[0], rest)
        let spin = simd_quatf(angle: foot.turn, axis: [0, 1, 0])
        // かかとは、つま先から後ろ上へ伸びる
        let sole = simd_distance(ankle, toe), up = spin.act([0, cos(foot.heel), -sin(foot.heel)])
        let upper = simd_distance(root, middle), lower = simd_distance(middle, ankle)
        // 足が届かないときは、肩甲骨や骨盤がすべって、付け根ごと足のほうへ寄る
        let pull = foot.at + up * sole - positions[joints[0]], short = simd_length(pull) - (upper + lower) * 0.985
        if short > 0 { positions[joints[0]] += simd_normalize(pull) * min(short, limb < 2 ? 0.026 : 0.012) }
        let start = positions[joints[0]]
        var reach = foot.at + up * sole - start
        let length = max(simd_length(reach), 0.001), used = min(max(length, abs(upper - lower) + 0.012), (upper + lower) * 0.997)
        reach *= used / length
        let end = start + reach, along = reach / used
        var out = foot.bend - along * simd_dot(foot.bend, along)
        out = simd_length(out) > 0.001 ? simd_normalize(out) : [0, 0, 1]
        let depth = (upper * upper - lower * lower + used * used) / (2 * used)
        let knee = start + along * depth + out * max(upper * upper - depth * depth, 0).squareRoot()

        let restAlong = simd_normalize(ankle - root), restOut = (middle - root) - restAlong * simd_dot(middle - root, restAlong)
        let side = simd_cross(along, out), restSide = simd_cross(restAlong, simd_normalize(restOut))
        positions[joints[1]] = knee
        positions[joints[2]] = end
        turns[joints[0]] = Self.frame(knee - start, side) * Self.frame(middle - root, restSide).inverse
        turns[joints[1]] = Self.frame(end - knee, side) * Self.frame(ankle - middle, restSide).inverse
        turns[joints[2]] = Self.frame(foot.at - end, spin.act([1, 0, 0])) * Self.frame(toe - ankle, [1, 0, 0]).inverse
        positions[joints[3]] = end + turns[joints[2]].act(toe - ankle)
        turns[joints[3]] = spin * simd_quatf(angle: -foot.toe, axis: [1, 0, 0])
        // 付け根の補助の骨は、胴と脚の中間を向く
        hang(Bones.hubs + limb, rest)
        positions[Bones.hubs + limb] = simd_mix(positions[Bones.hubs + limb], start, [0.5, 0.5, 0.5])
        turns[Bones.hubs + limb] = simd_slerp(turns[Bones.parents[joints[0]]], turns[joints[0]], 0.5)
    }

    /// 骨につけた点が、いまどこにあるか
    func place(_ point: SIMD3<Float>, on bone: Int, of plan: PetPlan) -> SIMD3<Float> { positions[bone] + turns[bone].act(point - plan.rest[bone]) }

    /// 脚の付け根と背骨の曲がり具合。似た姿勢ほど、近い値になる
    var bends: [Float] {
        var bends: [Float] = []
        for limb in 0..<4 {
            let root = Bones.leg(limb, 0), aim = turns[Bones.parents[root]].inverse.act(simd_normalize(positions[root + 1] - positions[root]))
            bends += [aim.x, aim.y, aim.z]
        }
        for bone in [Bones.chest, Bones.neck] {
            let ahead = (turns[Bones.pelvis].inverse * turns[bone]).act([0, 0, 1])
            bends += [ahead.y, ahead.z]
        }
        return bends
    }
}
