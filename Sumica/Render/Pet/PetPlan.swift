import simd

/// 四つ足の動物の型。骨の位置と肉づきを、値だけで持つ。
/// 面の張り方・骨の曲げ方・動かし方は `Pet/` の中で共通なので、別の体型や別の動物は、この値を差し替えれば作れる。
/// x が左右（+x が左半身）、y が上、z が鼻の向き。長さはメートルで、立った腰の高さが 0.2 ほどになる縮尺で書く。
/// 歩幅や足を上げる高さが、その縮尺で決めてあるため。実際の大きさは `PetMotion` の `size` で決める
nonisolated struct PetPlan {
    /// 肉のかたまり1つ。骨について動く
    struct Lump {
        enum Form {
            case egg(SIMD3<Float>)
            /// 太さの変わる丸い棒。もう一方の端は、別の骨についてもよい
            case rod(to: SIMD3<Float>, on: Int, from: Float, end: Float)
        }

        var bone: Int
        var at: SIMD3<Float>
        var form: Form
        /// 前のかたまりとつなぐ、なめらかさの幅
        var blend: Float
        /// 足すのではなく、くぼませる
        var isHollow = false
    }

    /// 胴・脚・尻尾などのまとまり
    struct Part {
        var lumps: [Lump]
        /// 体とつなぐ、なめらかさの幅
        var blend: Float
        /// 付け根から先への骨。空なら、胴の骨について動く
        var bones: [Int] = []
        /// `bones` の2本目からの関節の、曲がりをなじませる幅
        var soft: [Float] = []
        /// 体とこの部分のどちらの骨につくかを、面までの距離の差で分ける幅
        var border = SIMD2<Float>(0, 1)
        /// 付け根の補助の骨。胴と脚の中間を向く
        var hub: Int?
        /// 姿勢ごとの肉づきの直しを受ける割合。`bones` と同じ並び
        var refit: [Float] = []
    }

    /// 骨の関節の位置。並びは `Bones`
    var rest: [SIMD3<Float>]
    /// 先頭は胴
    var parts: [Part]
    /// 格子の目の大きさと、細かく刻む範囲
    var cell: Float
    var fineCell: Float
    var fine: (x: [ClosedRange<Float>], y: [ClosedRange<Float>], z: [ClosedRange<Float>])
    /// 肉づきを直す姿勢。`PetBody.fitLimit` 個まで
    var fits: [PetPose]
    /// 尻尾が床にもぐらない高さ
    var tailRadius: Float

    /// 骨の番号。どの四つ足でも同じ
    enum Bones {
        static let pelvis = 0, loin = 1, ribs = 2, chest = 3, neck = 4, head = 5, leftEar = 6, rightEar = 7
        static let spine = [pelvis, loin, ribs, chest, neck, head]
        static let tail = 8, tailCount = 8
        /// 脚は、上から順に4本。左前・右前・左後ろ・右後ろの順に並ぶ
        static let legs = tail + tailCount
        static let hubs = legs + 16
        static let count = hubs + 4

        static func leg(_ limb: Int, _ part: Int) -> Int { legs + limb * 4 + part }

        static let parents: [Int] = {
            var parents = [-1, pelvis, loin, ribs, chest, neck, head, head]
            for i in 0..<tailCount { parents.append(i == 0 ? pelvis : tail + i - 1) }
            for limb in 0..<4 {
                for part in 0..<4 { parents.append(part > 0 ? leg(limb, part - 1) : limb < 2 ? chest : pelvis) }
            }
            return parents + [chest, chest, pelvis, pelvis]
        }()

        /// 反対側の同じ骨
        static func mirror(_ bone: Int) -> Int {
            switch bone {
            case leftEar: rightEar
            case rightEar: leftEar
            case legs..<hubs: legs + (((bone - legs) / 4) ^ 1) * 4 + (bone - legs) % 4
            case hubs...: hubs + ((bone - hubs) ^ 1)
            default: bone
            }
        }
    }
}

nonisolated extension PetPlan.Lump {
    static func egg(_ bone: Int, _ at: SIMD3<Float>, _ radius: SIMD3<Float>, blend: Float) -> Self { .init(bone: bone, at: at, form: .egg(radius), blend: blend) }

    static func rod(_ bone: Int, _ at: SIMD3<Float>, _ from: Float, to: SIMD3<Float>, on end: Int? = nil, _ radius: Float, blend: Float) -> Self {
        .init(bone: bone, at: at, form: .rod(to: to, on: end ?? bone, from: from, end: radius), blend: blend)
    }

    var hollow: Self {
        var lump = self
        lump.isHollow = true
        return lump
    }

    var mirrored: Self {
        let flip = SIMD3<Float>(-1, 1, 1)
        var lump = self
        lump.bone = PetPlan.Bones.mirror(bone)
        lump.at *= flip
        if case .rod(let to, let end, let from, let radius) = form { lump.form = .rod(to: to * flip, on: PetPlan.Bones.mirror(end), from: from, end: radius) }
        return lump
    }
}

nonisolated extension PetPlan.Part {
    /// 左半身の部分から、右半身の部分を作る
    var mirrored: Self {
        var part = self
        part.lumps = lumps.map(\.mirrored)
        part.bones = bones.map(PetPlan.Bones.mirror)
        part.hub = hub.map(PetPlan.Bones.mirror)
        return part
    }
}
