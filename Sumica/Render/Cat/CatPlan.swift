import simd

/// 猫の型。骨の位置と肉づき。
/// 骨の基準の姿は、立ち姿と座り姿の中間にしてある。どちらへも曲がりが小さく済み、太ももがつぶれにくい
nonisolated extension PetPlan {
    static let cat: PetPlan = {
        /// 頭の中心
        let skull = CatFace.center, big = CatFace.scale
        let tailLength: Float = 0.255, tailBase = SIMD3<Float>(0, 0.216, -0.166)

        // 左半身の脚。上から順に
        let arm: [SIMD3<Float>] = [[0.033, 0.176, 0.092], [0.038, 0.118, 0.064], [0.035, 0.043, 0.078], [0.035, 0.014, 0.088]]
        let leg: [SIMD3<Float>] = [[0.036, 0.176, -0.118], [0.049, 0.148, -0.049], [0.043, 0.088, -0.121], [0.042, 0.038, -0.106]]
        let flip = SIMD3<Float>(-1, 1, 1)

        var rest: [SIMD3<Float>] = [[0, 0.198, -0.115], [0, 0.203, -0.045], [0, 0.198, 0.022], [0, 0.193, 0.082], [0, 0.207, 0.110], [0, 0.230, 0.136]]
        let ear = skull + SIMD3<Float>(0.034, 0.036, -0.004) * big
        rest += [ear, ear * flip]
        rest += (0..<Bones.tailCount).map { tailBase - [0, 0, tailLength * Float($0) / Float(Bones.tailCount)] }
        rest += arm + arm.map { $0 * flip } + leg + leg.map { $0 * flip }
        rest += [arm[0], arm[0] * flip, leg[0], leg[0] * flip]

        let trunk = Part(
            lumps: [
                .egg(Bones.pelvis, [0, 0.186, -0.116], [0.064, 0.066, 0.068], blend: 0.05),
                .egg(Bones.loin, [0, 0.176, -0.035], [0.066, 0.066, 0.090], blend: 0.05),
                .egg(Bones.ribs, [0, 0.172, 0.050], [0.066, 0.070, 0.078], blend: 0.05),
                .egg(Bones.chest, [0, 0.176, 0.098], [0.056, 0.058, 0.044], blend: 0.03),
                .rod(Bones.chest, [0, 0.196, 0.090], 0.052, to: [0, 0.232, 0.142], on: Bones.neck, 0.050, blend: 0.03),
                // 肩甲骨。背中の線から少し出る
                .egg(Bones.chest, [0.026, 0.214, 0.064], [0.014, 0.022, 0.026], blend: 0.016),
                .egg(Bones.chest, [-0.026, 0.214, 0.064], [0.014, 0.022, 0.026], blend: 0.016),
            ],
            blend: 0.03, bones: Bones.spine, soft: [0.040, 0.040, 0.034, 0.030, 0.024], refit: [1, 1, 1, 1, 0.7, 0]
        )

        func face(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { skull + SIMD3(x, y, z) * big }
        /// 左右に1つずつ
        func pair(_ x: Float, _ y: Float, _ z: Float, _ radius: SIMD3<Float>, _ blend: Float) -> [Lump] {
            [Float(1), -1].map { .egg(Bones.head, face(x * $0, y, z), radius * big, blend: blend) }
        }
        let bowl: [Lump] = [
            // 子猫のように、おでこが広くて丸い
            .egg(Bones.head, face(0, 0.005, -0.005), SIMD3(0.056, 0.049, 0.051) * big, blend: 0.02),
            .egg(Bones.head, face(0, 0.022, 0.012), SIMD3(0.040, 0.029, 0.032) * big, blend: 0.026),
            // 鼻すじ。額から折れて、鼻先へ下りる
            .rod(Bones.head, face(0, 0.004, 0.0385), 0.0125 * big, to: face(0, -0.0108, 0.0515), 0.0068 * big, blend: 0.012),
        ]
        let jaw: [Lump] = [
            .egg(Bones.head, face(0, -0.0300, 0.0385), SIMD3(0.0112, 0.0074, 0.0105) * big, blend: 0.006),
        ]
        let head = Part(
            // ほおと、目の下の骨、口元の2つのふくらみ
            lumps: bowl + pair(0.0245, -0.0105, 0.0070, [0.0345, 0.0285, 0.0320], 0.022) + pair(0.0098, -0.0205, 0.0442, [0.0150, 0.0118, 0.0132], 0.005) + jaw
                // 目のくぼみ
                + pair(0.0278, -0.0040, 0.0480, [0.0184, 0.0152, 0.0136], 0.005).map(\.hollow),
            blend: 0.024
        )

        let hollow = CatFace.earHollow
        let leftEar = Part(
            lumps: [
                .rod(Bones.leftEar, face(0.0355, 0.0275, -0.0070), 0.0235 * big, to: face(0.0560, 0.0615, -0.0030), 0.0070 * big, blend: 0.01),
                // 前と外へ開いたくぼみ
                .rod(Bones.leftEar, skull + hollow.from * big, hollow.wide * big, to: skull + hollow.to * big, hollow.narrow * big, blend: 0.006).hollow,
            ],
            blend: 0.010, bones: [Bones.leftEar], border: [-0.002, 0.012]
        )

        let tail = Part(
            lumps: [.rod(Bones.pelvis, [0, 0.212, -0.148], 0.0175, to: tailBase, on: Bones.tail, 0.0170, blend: 0.02)]
                + (0..<Bones.tailCount).map { i in
                    let from = tailBase - [0, 0, tailLength * Float(i) / Float(Bones.tailCount)], thick = 0.0170 - 0.0026 * Float(i) / Float(Bones.tailCount)
                    // 先は丸くすぼまる
                    return .rod(Bones.tail + i, from, thick, to: from - [0, 0, tailLength / Float(Bones.tailCount)], i == Bones.tailCount - 1 ? 0.0095 : thick - 0.0005, blend: 0.004)
                },
            blend: 0.022, bones: (0..<Bones.tailCount).map { Bones.tail + $0 }, soft: [Float](repeating: 0.018, count: Bones.tailCount - 1), border: [-0.012, 0.010]
        )

        /// 足先。4本の指を1本ずつ付ける
        func paw(_ bone: Int, _ toe: SIMD3<Float>) -> [Lump] {
            // 真ん中の2本が前に出る
            [.egg(bone, toe + [0, -0.0005, 0.003], [0.0165, 0.0120, 0.0170], blend: 0.010)] + [SIMD2<Float>(0.0052, 0.0190), [-0.0052, 0.0190], [0.0138, 0.0125], [-0.0138, 0.0125]].map {
                .egg(bone, toe + [$0.x, -0.0035, $0.y], [0.0062, 0.0088, 0.0105], blend: 0.0028)
            }
        }
        let foreleg = Part(
            lumps: [
                .egg(Bones.hubs, arm[0] + [-0.004, 0.004, 0], [0.027, 0.042, 0.034], blend: 0.02),
                .rod(Bones.leg(0, 0), arm[0], 0.027, to: arm[1], 0.0205, blend: 0.02),
                .rod(Bones.leg(0, 1), arm[1], 0.0200, to: arm[2], 0.0140, blend: 0.014),
                .rod(Bones.leg(0, 2), arm[2], 0.0140, to: arm[3], 0.0138, blend: 0.010),
            ] + paw(Bones.leg(0, 3), arm[3]),
            blend: 0.022, bones: (0..<4).map { Bones.leg(0, $0) }, soft: [0.022, 0.013, 0.009], border: [-0.030, 0.024], hub: Bones.hubs, refit: [1, 0.3, 0, 0]
        )
        let along = leg[1] - leg[0], thigh: SIMD3<Float> = leg[0] + along * 0.25
        let hindleg = Part(
            lumps: [
                .egg(Bones.leg(2, 0), thigh + [-0.002, 0, 0], [0.037, 0.052, 0.058], blend: 0.03),
                .rod(Bones.leg(2, 0), thigh, 0.040, to: leg[1], 0.0265, blend: 0.03),
                .rod(Bones.leg(2, 1), leg[1], 0.0250, to: leg[2], 0.0125, blend: 0.020),
                .rod(Bones.leg(2, 2), leg[2], 0.0125, to: leg[3], 0.0130, blend: 0.010),
            ] + paw(Bones.leg(2, 3), leg[3]),
            blend: 0.028, bones: (0..<4).map { Bones.leg(2, $0) }, soft: [0.024, 0.013, 0.009], border: [-0.034, 0.026], hub: Bones.hubs + 2, refit: [1, 0.6, 0, 0]
        )

        return PetPlan(
            rest: rest, parts: [trunk, head, foreleg, foreleg.mirrored, hindleg, hindleg.mirrored, leftEar, leftEar.mirrored, tail],
            cell: 0.0074, fineCell: 0.0042, fine: ([0...0.076], [-1...0.032, 0.205...1], [0.095...1]),
            fits: [.stand, .sit, .loaf, .curl, .stretch, .side, .belly], tailRadius: 0.015
        )
    }()
}
