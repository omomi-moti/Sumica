import Foundation
import RealityKit
import simd

/// 水回りとキッチンに置く物の形違い
extension FurnitureBuilder {
    // MARK: - お風呂

    /// 縁が外へ巻いた、足つきの湯船
    func clawTub(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, h: Float = 0.56, water: Float = 0.43
        // 頭と足のほうで、縁が反り上がる
        func swoop(_ p: SIMD3<Float>) -> SIMD3<Float> { [p.x, p.y + 0.075 * Ease.smooth(0.24, h, p.y) * p.z * p.z / 0.45, p.z] }
        let rings: [(y: Float, half: SIMD2<Float>)] = [
            (0.115, [0.002, 0.002]), (0.115, [0.185, 0.42]), (0.135, [0.225, 0.475]), (0.220, [0.285, 0.555]), (0.360, [0.325, 0.605]), (0.500, [0.340, 0.625]),
            (0.520, [0.352, 0.640]), (0.525, [0.372, 0.662]), (0.545, [0.380, 0.670]), (0.560, [0.370, 0.660]), (0.562, [0.345, 0.635]), (0.545, [0.322, 0.610]),
            (0.360, [0.300, 0.580]), (0.230, [0.255, 0.520]), (0.165, [0.180, 0.430]), (0.155, [0.002, 0.002]),
        ]
        func bowl(_ rings: ArraySlice<(y: Float, half: SIMD2<Float>)>) -> Sculpt { .loft(rings.map { .init(y: $0.y, half: $0.half, corner: $0.half.x * 0.96) }, around: 64, bend: swoop) }
        kit.form(bowl(rings[0...5]), accent, .ceramic, in: e)
        kit.form(bowl(rings[5...]), Palette.white, .ceramic, in: e)
        kit.form(.pad([0.612, 0.016, 1.180], corner: 0.295, edge: 0.004), RGB(0x86CFD8), at: [0, water - 0.008, 0], rough: 0.06, in: e)
        // 泡
        var random = SeededRandom("bubble")
        kit.form(.joined((0..<26).map { i in
            let angle: Float = random.range(0...(2 * .pi)), out: Float = random.unit().squareRoot(), size: Float = random.range(0.022...0.050)
            return Sculpt.ball(size, around: 14).placed(at: [cos(angle) * out * 0.17 - 0.06, water + size * 0.15, sin(angle) * out * 0.20 - 0.28])
        }), Palette.white, rough: 0.5, in: e)
        duck(at: [0.09, water + 0.045, 0.20], in: e)
        // 猫の足のように、先が丸く開いた脚
        let brass = Palette.marigold.mixed(Palette.walnut, 0.35)
        var feet: [Sculpt] = []
        for x: Float in [-1, 1] { for z: Float in [-1, 1] {
            let knee: SIMD3<Float> = [x * 0.215, 0.185, z * 0.40]
            feet.append(.tube([knee, knee + [x * 0.045, -0.055, z * 0.030], knee + [x * 0.035, -0.115, z * 0.025], knee + [x * 0.050, -0.158, z * 0.040]], 0.026, end: 0.018))
            for toe: Float in [-0.7, 0, 0.7] {
                let ahead = turn(toe, [0, 1, 0]).act(simd_normalize([x, 0, z * 0.8]) * 0.020)
                feet.append(Sculpt.ball(0.018, around: 12).placed(at: knee + [x * 0.052, -0.167, z * 0.042] + ahead))
            }
        } }
        // 縁に立つ、首の曲がった蛇口
        let back: Float = -0.655, rim: Float = 0.615
        feet.append(.tube([[0, rim - 0.02, back], [0, rim + 0.10, back], [0, rim + 0.155, back + 0.045], [0, rim + 0.130, back + 0.105], [0, rim + 0.095, back + 0.115]], 0.012))
        for x: Float in [-0.075, 0.075] {
            feet.append(.tube([[x, rim - 0.02, back], [x, rim + 0.045, back]], 0.010, isSmooth: false))
            feet.append(.tube([[x - 0.026, rim + 0.050, back], [x + 0.026, rim + 0.050, back]], 0.007, isSmooth: false))
            feet.append(.tube([[x, rim + 0.050, back - 0.026], [x, rim + 0.050, back + 0.026]], 0.007, isSmooth: false))
        }
        kit.form(.joined(feet), brass, .metal, in: e)
        surface(f, 0, 0.10, w: 0.50, d: 0.86, y: water)
    }

    func hinokiStool(_ f: Furniture) {
        var wood: [Sculpt] = [.block([0.32, 0.030, 0.24], r: 0.010, at: [0, 0.225, 0])]
        for x: Float in [-0.125, 0.125] { wood.append(.block([0.026, 0.212, 0.215], r: 0.007, at: [x, 0.106, 0])) }
        wood.append(.block([0.235, 0.050, 0.022], r: 0.006, at: [0, 0.150, 0]))
        kit.form(.joined(wood), Self.hinoki, .wood, in: f.entity)
        surface(f, w: 0.28, d: 0.20, y: 0.240)
    }

    /// 板を輪に組み、銅のたがで締めた片手桶
    func hinokiPail(_ f: Furniture) {
        let e = f.entity, staves: Float = 14
        kit.form(.lathe([[0, 0.004], [0.100, 0.004], [0.112, 0.120], [0.100, 0.120], [0.090, 0.020], [0, 0.018]], round: 0.003, around: 84, isStanding: true) { p in
            // 板の合わせ目だけ、わずかにへこませる
            let seam: Float = 1 - 0.016 * pow(abs(cos(atan2(p.z, p.x) * staves / 2)), 14)
            return [p.x * seam, p.y, p.z * seam]
        }, Self.hinoki, .wood, in: e)
        // 1枚だけ長い板が、持ち手になる
        kit.form(.block([0.034, 0.182, 0.011], r: 0.005, at: [0, 0.092, 0.1085], turn: turn(0.10, [1, 0, 0])), Self.hinoki, .wood, in: e)
        kit.form(.joined([Float(0.030), 0.088].map { y in
            let r: Float = 0.1005 + (y - 0.004) * 0.1035
            return .lathe([[r - 0.002, y - 0.006], [r + 0.0025, y - 0.006], [r + 0.0035, y + 0.006], [r - 0.002, y + 0.006]], round: 0.001, around: 56)
        }), RGB(0xC98A5E), .metal, in: e)
    }

    private static let hinoki = RGB(0xE8C795)

    // MARK: - 洗濯機

    /// 上のふたから入れる洗濯機
    func topWasher(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, slope: Float = 0.15, tilt = turn(atan(slope), [1, 0, 0])
        // 上の面は、手前へ下がる
        kit.form(.pad([0.54, 0.86, 0.555], corner: 0.045, edge: 0.022, fine: true) { p in [p.x, p.y - Ease.smooth(0.2, 0.43, p.y) * slope * p.z, p.z] }, accent, at: [0, 0.475, 0], rough: 0.35, in: e)
        kit.form(.joined([Float(-0.21), 0.21].flatMap { x in [Float(-0.2), 0.2].map { .tube([[x, 0.025, $0], [x, 0.060, $0]], 0.024, isSmooth: false, around: 16) } }), Palette.ink, in: e)
        func top(_ x: Float, _ z: Float, _ up: Float) -> SIMD3<Float> { [x, 0.905 - slope * z + up, z] }
        // 窓のあるふた
        kit.form(.pad([0.455, 0.022, 0.385], corner: 0.045, edge: 0.008), accent.mixed(Palette.white, 0.25), at: top(0, 0.045, 0.008), rough: 0.35, turn: tilt, in: e)
        kit.form(.pad([0.360, 0.008, 0.270], corner: 0.050, edge: 0.003), RGB(0x54697A), at: top(0, 0.030, 0.0185), rough: 0.08, turn: tilt, in: e)
        kit.form(.pad([0.150, 0.014, 0.024], corner: 0.011, edge: 0.005), Palette.steel, at: top(0, 0.212, 0.020), .metal, turn: tilt, in: e)
        // 奥の操作盤
        kit.form(.pad([0.500, 0.034, 0.095], corner: 0.022, edge: 0.012), accent.mixed(Palette.stone, 0.45), at: top(0, -0.212, 0.014), rough: 0.35, turn: tilt, in: e)
        kit.form(.pad([0.130, 0.004, 0.045], corner: 0.008, edge: 0.0015), Palette.ink, at: top(0.02, -0.212, 0.0315), rough: 0.2, turn: tilt, in: e)
        let round = Sculpt.lathe([[0, 0], [0.013, 0], [0.013, 0.006], [0, 0.006]], round: 0.002, around: 20)
        kit.form(.joined([Float(-0.195), -0.145, -0.095].map { round.placed(at: top($0, -0.212, 0.030), turn: tilt) }), Palette.white, rough: 0.35, in: e)
        kit.form(round.placed(at: top(0.185, -0.212, 0.030), turn: tilt), Palette.tomato, rough: 0.35, in: e)
        // 手前の、手を掛けるくぼみと銘板
        kit.form(.pad([0.420, 0.006, 0.008], corner: 0.003, edge: 0.0025), accent.mixed(Palette.ink, 0.30), at: [0, 0.150, 0.276], in: e)
        kit.form(.pad([0.095, 0.024, 0.006], corner: 0.0028, edge: 0.0025), Palette.steel, at: [-0.175, 0.790, 0.277], .metal, in: e)
        surface(f, 0, 0.045, w: 0.42, d: 0.34, y: 0.918)
    }

    // MARK: - ごみ箱と冷蔵庫

    /// 踏むとふたが開くごみ箱
    func pedalBin(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.pad([0.270, 0.505, 0.270], corner: 0.070, edge: 0.010, fine: true) { p in [p.x * (1 + 0.05 * p.y), p.y, p.z * (1 + 0.05 * p.y)] }, accent, at: [0, 0.285, -0.015], rough: 0.4, in: e)
        kit.form(.pad([0.262, 0.036, 0.262], corner: 0.068, edge: 0.005), Palette.ink, at: [0, 0.018, -0.015], in: e)
        kit.form(.pad([0.288, 0.016, 0.288], corner: 0.076, edge: 0.006), Palette.steel, at: [0, 0.541, -0.015], .metal, in: e)
        kit.form(.pad([0.286, 0.066, 0.286], corner: 0.076, edge: 0.030, crown: 0.010, fine: true), accent, at: [0, 0.582, -0.015], rough: 0.4, in: e)
        kit.form(.joined([
            .pad([0.105, 0.012, 0.052], corner: 0.020, edge: 0.005).placed(at: [0, 0.030, 0.142], turn: turn(0.12, [1, 0, 0])), .block([0.046, 0.034, 0.016], r: 0.005, at: [0, 0.566, -0.166]),
        ]), Palette.steel, .metal, in: e)
        surface(f, 0, -0.015, w: 0.20, d: 0.20, y: 0.614)
    }

    /// 上が観音開き、下が引き出しの冷蔵庫
    func bigFridge(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, front: Float = 0.262
        kit.box([0.67, 1.65, 0.54], accent, at: [0, 0.872, -0.050], r: 0.022, rough: 0.35, in: e)
        kit.box([0.62, 0.06, 0.48], Palette.ink, at: [0, 0.032, -0.05], r: 0.006, in: e)
        // 扉どうしを少し離して、閉じ目を見せる
        var doors: [Sculpt] = [Float(-0.1685), 0.1685].map { .block([0.331, 0.890, 0.070], r: 0.018, at: [$0, 1.248, front]) }
        doors += [.block([0.668, 0.330, 0.070], r: 0.018, at: [0, 0.628, front]), .block([0.668, 0.385, 0.070], r: 0.018, at: [0, 0.262, front])]
        kit.form(.joined(doors), accent, rough: 0.30, in: e)
        var bars: [Sculpt] = [Float(-0.030), 0.030].map { x in
            .tube([[x, 0.98, front + 0.032], [x, 0.99, front + 0.056], [x, 1.18, front + 0.058], [x, 1.37, front + 0.056], [x, 1.38, front + 0.032]], 0.008)
        }
        for y: Float in [0.745, 0.405] {
            bars.append(.tube([[-0.20, y, front + 0.032], [-0.19, y, front + 0.056], [0, y, front + 0.058], [0.19, y, front + 0.056], [0.20, y, front + 0.032]], 0.008))
        }
        kit.form(.joined(bars), Palette.steel, .metal, in: e)
        // 扉の表示と、留めた紙
        let face: Float = front + 0.036
        kit.box([0.055, 0.110, 0.004], Palette.ink, at: [-0.255, 1.36, face], r: 0.0018, rough: 0.15, in: e)
        kit.box([0.110, 0.140, 0.003], Palette.white, at: [0.180, 1.42, face], r: 0.001, turn: turn(0.05, [0, 0, 1]), in: e)
        kit.box([0.080, 0.080, 0.003], Palette.marigold, at: [0.235, 1.27, face], r: 0.001, turn: turn(-0.08, [0, 0, 1]), in: e)
        let pin = Sculpt.lathe([[0, 0], [0.011, 0], [0.011, 0.008], [0, 0.008]], round: 0.003, around: 20), facing = turn(.pi / 2, [1, 0, 0])
        kit.form(.joined([pin.placed(at: [0.177, 1.480, face], turn: facing), pin.placed(at: [0.237, 1.300, face], turn: facing)]), Palette.tomato, in: e)
        surface(f, 0, -0.02, w: 0.58, d: 0.50, y: 1.697)
    }
}
