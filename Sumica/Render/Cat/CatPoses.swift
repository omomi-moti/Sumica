import simd

/// 猫の決まった姿勢。値は、描いた絵を見て決めた
nonisolated extension PetPose {
    /// 左右の脚をまとめて決める。`side` は左が 1、右が -1
    private static func feet(_ front: (Float) -> Foot, _ back: (Float) -> Foot) -> [Foot] { [front(1), front(-1), back(1), back(-1)] }

    static let stand: PetPose = {
        var p = PetPose(feet: feet { Foot(at: [0.035 * $0, 0.014, 0.090], heel: 0.33, bend: [0.10 * $0, 0, -1]) } _: { Foot(at: [0.040 * $0, 0.014, -0.136], heel: 0.31, bend: [0.18 * $0, 0, 1]) })
        p.hip = [0, 0.198, -0.115]
        p.neck.x = 0.10
        p.tailRoot = [0.55, 0]
        p.tailTip = [1.25, 0]
        p.lid = 0.08
        return p
    }()

    static let sit: PetPose = {
        var p = stand
        p.hip = [0, 0.066, -0.066]
        // 背中を丸める
        p.pelvis.x = 0.66
        p.loin.x = 0.12
        p.ribs.x = -0.06
        p.chest.x = -0.22
        p.neck.x = -0.08
        p.tailRoot = [-0.45, 0.6]
        p.tailTip = [0, 2.9]
        p.feet = feet { Foot(at: [0.022 * $0, 0.014, 0.090], heel: 0.10, turn: 0.12 * $0, bend: [0.15 * $0, -0.7, -1]) }
            _: { Foot(at: [0.058 * $0, 0.014, 0.034], heel: 1.50, turn: 0.30 * $0, bend: [0.35 * $0, 0.6, 1]) }
        return p
    }()

    static let loaf: PetPose = {
        var p = stand
        p.hip = [0, 0.066, -0.066]
        p.pelvis.x = 0.24
        p.loin.x = 0
        p.ribs.x = -0.20
        p.chest.x = -0.14
        p.neck.x = 0.05
        p.tailRoot = [0, 0.7]
        p.tailTip = [0, 3.0]
        p.feet = feet { Foot(at: [0.020 * $0, 0.016, 0.085], heel: -1.45, bend: [0.10 * $0, 0, -1]) }
            _: { Foot(at: [0.052 * $0, 0.014, 0.030], heel: 1.52, turn: 0.1 * $0, bend: [0.25 * $0, 0.5, 1]) }
        return p
    }()

    static let stretch: PetPose = {
        var p = stand
        p.hip = [0, 0.205, -0.090]
        p.pelvis.x = -0.62
        p.loin.x = -0.10
        p.ribs.x = 0.22
        p.chest.x = 0.20
        p.neck.x = 0.45
        p.head.x = 0.20
        p.tailRoot = [1.0, 0]
        p.tailTip = [1.9, 0]
        for i in 0..<2 { p.feet[i] = Foot(at: [p.feet[i].at.x, 0.014, 0.215], heel: 1.25, bend: [i == 0 ? 0.15 : -0.15, -0.3, -1]) }
        return p
    }()

    /// 身をかがめる。寝そべる前と、跳ぶ前に通る
    static let crouch: PetPose = {
        var p = stand
        p.hip = [0, 0.112, -0.095]
        p.pelvis.x = 0.06
        p.ribs.x = -0.10
        p.chest.x = -0.08
        p.neck.x = 0.05
        p.tailRoot = [0.10, 0]
        p.tailTip = [0.15, 0.4]
        for i in 0..<2 {
            // ひじを低く保つ。上がると、背中の毛を突き抜ける
            p.feet[i].at.z += 0.030
            p.feet[i].bend = [i == 0 ? 0.25 : -0.25, -0.8, -1]
        }
        for i in 2..<4 { p.feet[i].heel = 1.15 }
        for i in 2..<4 { p.feet[i].at.z = -0.070 }
        return p
    }()

    /// 獲物をねらう。胸を床すれすれまで下げ、腰だけを残す
    static let stalk: PetPose = {
        var p = crouch
        p.hip = [0, 0.128, -0.090]
        p.pelvis.x = -0.20
        p.loin.x = -0.05
        p.ribs.x = 0.02
        p.chest.x = 0.05
        p.neck.x = 0.02
        p.head.x = 0.06
        p.ears = [-0.25, -0.25]
        p.tailRoot = [-0.05, 0]
        p.tailTip = [0.05, 0.2]
        for i in 0..<2 { p.feet[i].at.z = 0.143 }
        return p
    }()

    /// そろえた前足で、獲物を押さえる
    static let pin: PetPose = {
        var p = stand
        p.hip = [0, 0.188, -0.100]
        p.pelvis.x = -0.44
        p.ribs.x = 0.04
        p.neck.x = 0.06
        p.head.x = -0.50
        p.ears = [-0.2, -0.2]
        p.tailRoot = [0.95, 0]
        p.tailTip = [1.5, 0.5]
        for i in 0..<2 { p.feet[i] = Foot(at: [i == 0 ? 0.019 : -0.019, 0.016, 0.165], heel: 0.75, bend: [i == 0 ? 0.25 : -0.25, -0.2, -1]) }
        for i in 2..<4 { p.feet[i].at.z = -0.125 }
        return p
    }()

    /// 宙で体を立てて、上へ前足を伸ばす
    static let reach: PetPose = {
        var p = stand
        p.hip = [0, 0.190, -0.070]
        p.pelvis.x = 1.05
        p.loin.x = 0.10
        p.ribs.x = -0.05
        p.neck.x = -0.35
        p.head.x = 0.70
        p.ears = [-0.1, -0.1]
        p.tailRoot = [-0.6, 0]
        p.tailTip = [-0.1, 0.3]
        p.feet = feet { Foot(at: [0.034 * $0, 0.480, 0.085], heel: -1.5, toe: 0.9, bend: [0.4 * $0, -0.5, -1]) }
            _: { Foot(at: [0.042 * $0, 0.028, -0.115], heel: 0.35, toe: -0.8, bend: [0.18 * $0, 0, 1]) }
        return p
    }()

    /// 横に寝て、背中を丸める
    static let curl: PetPose = {
        /// 体を横に倒した角度。この分だけ曲げる向きも傾けると、背骨が床の上で弧を描く
        let lean: Float = 1.15
        func round(_ angle: Float) -> SIMD3<Float> { [-angle * sin(lean), angle * cos(lean), 0] }
        var p = stand
        p.hip = [-0.060, 0.060, -0.055]
        p.pelvis = [0, -0.15, lean]
        p.loin = round(0.72)
        p.ribs = round(0.78)
        p.chest = round(0.72)
        p.neck = round(0.62)
        p.head = [0.10, 2.70, 0.35]
        p.tailRoot = [0, -0.95]
        p.tailTip = [0, -2.6]
        p.lid = 1
        p.feet = feet { Foot(at: [0.062, 0.028 - 0.014 * $0, 0.012], heel: 1.4, turn: 1.6, bend: [0.5, -0.8, -0.4]) }
            _: { Foot(at: [0.045, 0.030 - 0.014 * $0, -0.035], heel: 1.4, turn: 1.2, bend: [0.4, 0, 1]) }
        return p
    }()

    /// 香箱と丸まりの間に通る。足を体の下に集めて、転がる途中で背中へ突き出ないようにする
    static let tuck: PetPose = {
        var p = loaf.mixed(curl, 0.4)
        let feet: [(at: SIMD3<Float>, bend: SIMD3<Float>)] = [
            ([0.008, 0.030, 0.101], [0.80, -0.70, -0.25]), ([0.010, 0.024, 0.128], [0.54, -0.41, -0.33]),
            ([0.087, 0.030, 0.011], [0.10, -0.40, 0.37]), ([-0.049, 0.019, 0.006], [-0.40, -0.99, 0.65]),
        ]
        for i in 0..<4 { (p.feet[i].at, p.feet[i].bend) = feet[i] }
        return p
    }()

    /// あおむけに転がった姿勢を作る。`lean` は体を横に倒した角度で、おなかは +x の側を向く。
    /// 足は、体を起こしていたときの腰からの位置で決める
    private static func rolled(_ lean: Float, height: Float, _ front: (Float) -> Foot, _ back: (Float) -> Foot) -> PetPose {
        var p = stand
        let roll = simd_quatf(angle: lean, axis: [0, 0, 1])
        p.hip = [-0.02, height, -0.085]
        p.pelvis = [0, 0, lean]
        p.feet = feet(front, back).map { foot in
            var foot = foot
            (foot.at, foot.bend) = (p.hip + roll.act(foot.at), roll.act(foot.bend))
            return foot
        }
        return p
    }

    /// 横に倒れたところ。あおむけになる前と、起き上がる前に通る
    static let side: PetPose = {
        var p = rolled(1.30, height: 0.058) { Foot(at: [0.030 * $0, -0.120, 0.250], heel: 1.0, toe: -0.3, turn: -0.6, bend: [0.2 * $0, 0, -1]) }
            _: { Foot(at: [0.035 * $0, -0.140, 0.040], heel: 1.4, toe: -0.2, turn: 0.9, bend: [0.2 * $0, 0, 1]) }
        p.ribs.x = -0.10
        p.neck.x = -0.10
        p.head = [0.10, 0.75, 0.45]
        p.tailRoot = [0, -0.2]
        p.tailTip = [0.05, -0.9]
        p.lid = 0.3
        return p
    }()

    /// あおむけで、おなかを見せる
    static let belly: PetPose = {
        var p = rolled(2.25, height: 0.050) { Foot(at: [0.030 * $0, -0.088, 0.215], heel: 0.94, toe: -0.6, turn: -1.57, bend: [0.5 * $0, 0, -1]) }
            _: { Foot(at: [0.062 * $0, -0.120, 0.045], heel: 2.0, toe: 0.2, turn: 1.2, bend: [0.8 * $0, 0, 0.8]) }
        p.loin.x = -0.12
        p.ribs.x = -0.16
        p.chest.x = -0.12
        p.neck.x = -0.35
        p.head = [0.25, 1.25, 1.0]
        p.tailRoot = [0, -0.2]
        p.tailTip = [0.10, -1.3]
        p.lid = 0.35
        return p
    }()
}
