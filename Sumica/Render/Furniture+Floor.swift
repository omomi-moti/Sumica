import Foundation
import RealityKit
import simd

/// 床に敷く物と、植物の形違い
extension FurnitureBuilder {
    // MARK: - 敷物

    func checkRug(_ f: Furniture, _ accent: RGB) {
        mat([1.60, 1.20], corner: 0.03, thick: 0.014, accent, at: 0.004, in: f.entity)
        let cell: Float = 0.19, columns = 8, rows = 6
        var tiles: [Sculpt] = []
        for i in 0..<(columns * rows) where (i % columns + i / columns).isMultiple(of: 2) {
            let x: Float = (Float(i % columns) - Float(columns - 1) / 2) * cell, z: Float = (Float(i / columns) - Float(rows - 1) / 2) * cell
            tiles.append(.block([cell, 0.004, cell], r: 0.002, at: [x, 0.0115, z]))
        }
        kit.form(.joined(tiles), RGB(0xF3E9D6), .fabric, in: f.entity)
    }

    /// 縁のない畳を4枚。目の向きが変わるので、互い違いに明るさが変わって見える
    func tatamiRug(_ f: Furniture) {
        let half: Float = 0.43
        for isLight in [true, false] {
            let places: [SIMD2<Float>] = isLight ? [[-1, -1], [1, 1]] : [[1, -1], [-1, 1]]
            kit.form(.joined(places.map { place in
                Sculpt.pad([0.852, 0.020, 0.852], corner: 0.010, edge: 0.006).placed(at: [place.x * half, 0.004, place.y * half], turn: isLight ? nil : turn(.pi / 2, [0, 1, 0]))
            }), isLight ? RGB(0xCFCF97) : RGB(0xB9C184), .fabric, in: f.entity)
        }
    }

    /// 羊の形をした、毛足の長い敷物
    func furRug(_ f: Furniture, _ accent: RGB) {
        kit.form(.pad([1.04, 0.032, 0.66], corner: 0.28, edge: 0.014, crown: 0.012, fine: true) { p in
            let angle = atan2(p.z / 0.33, p.x / 0.52), far: Float = simd_length(SIMD2(p.x / 0.52, p.z / 0.33))
            // 四隅の足と、くびれた胴
            let shape: Float = 1 + (0.075 * -cos(angle * 4) + 0.030 * cos(angle * 2) + 0.012 * sin(angle * 23)) * far
            let tuft: Float = sin(p.x * 74 + sin(p.z * 40) * 2) * sin(p.z * 81 + sin(p.x * 33) * 2)
            return [p.x * shape, p.y + (p.y > 0 ? 0.0035 * tuft : 0), p.z * shape]
        }, accent, at: [0, 0.012, 0], .fabric, in: f.entity)
    }

    func stripeRug(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        mat([1.62, 1.10], corner: 0.02, thick: 0.014, RGB(0xF3E9D6), at: 0.004, in: e)
        kit.form(.joined((0..<5).map { .block([0.162, 0.004, 1.098], r: 0.002, at: [(Float($0) - 2) * 0.324, 0.0115, 0]) }), accent, .fabric, in: e)
        // 太い縞に添えた細い線
        let lines: [Sculpt] = (0..<5).flatMap { i in [Float(-0.100), 0.100].map { .block([0.010, 0.004, 1.098], r: 0.002, at: [(Float(i) - 2) * 0.324 + $0, 0.0112, 0]) } }
        kit.form(.joined(lines.filter { abs($0.positions.first?.x ?? 0) < 0.80 }), Palette.marigold, .fabric, in: e)
        // 端の房
        let tassels: [Sculpt] = (0..<27).flatMap { i in [Float(-0.828), 0.828].map { .block([0.044, 0.007, 0.014], r: 0.003, at: [$0, 0.005, (Float(i) - 13) * 0.040]) } }
        kit.form(.joined(tassels), RGB(0xF3E9D6), .fabric, in: e)
    }

    /// 花の形に切った、毛足のある敷物
    func flowerRug(_ f: Furniture, _ accent: RGB) {
        func flower(_ radius: Float, _ thick: Float) -> Sculpt {
            .pad([radius * 2, thick, radius * 2], corner: radius, edge: min(thick * 0.48, 0.010), fine: true) { p in
                let petal: Float = 0.76 + 0.24 * abs(cos(atan2(p.z, p.x) * 3)).squareRoot()
                return [p.x * petal, p.y, p.z * petal]
            }
        }
        kit.form(flower(0.65, 0.016), RGB(0xFBF4E6), at: [0, 0.004, 0], .fabric, in: f.entity)
        kit.form(flower(0.60, 0.010), accent, at: [0, 0.011, 0], .fabric, in: f.entity)
        kit.form(flower(0.36, 0.006), accent.mixed(Palette.white, 0.35), at: [0, 0.0155, 0], .fabric, in: f.entity)
        kit.cylinder(0.150, 0.010, Palette.marigold, at: [0, 0.0175, 0], r: 0.004, .fabric, in: f.entity)
    }

    /// 踏むとすぐ乾く石のマット。いま踏んだ足あとが残っている
    func stoneMat(_ f: Furniture) {
        let e = f.entity, stone = RGB(0xD9D5CB)
        kit.form(.pad([0.60, 0.020, 0.40], corner: 0.030, edge: 0.004), stone, at: [0, 0.010, 0], rough: 1, in: e)
        var wet: [Sculpt] = []
        for side: Float in [-1, 1] {
            let foot: SIMD3<Float> = [side * 0.085, 0.0198, side * 0.012], around = turn(side * -0.12, [0, 1, 0])
            // 土踏まずでくびれた足の裏と、5本の指
            wet.append(.pad([0.076, 0.002, 0.175], corner: 0.036, edge: 0.001, fine: true) { p in
                let arch: Float = 1 - 0.36 * exp(-pow((p.z - 0.018) / 0.036, 2)), heel: Float = 1 - 0.22 * Ease.smooth(0.02, 0.08, p.z)
                return [(p.x * side * arch * heel + 0.010 * (1 - arch)) * side, p.y, p.z]
            }.placed(at: foot, turn: around))
            for i in 0..<5 {
                let t: Float = Float(i) / 4, size: Float = 0.0125 - 0.0055 * t
                let toe: SIMD3<Float> = [side * (-0.028 + 0.060 * t), 0, -0.103 + 0.022 * t * t]
                wet.append(Sculpt.lathe([[0, -0.001], [size, -0.001], [size, 0.001], [0, 0.001]], round: 0, around: 16).placed(at: foot + around.act(toe)))
            }
        }
        kit.form(.joined(wet), stone.mixed(Palette.ink, 0.20), rough: 0.9, in: e)
    }

    // MARK: - 植物

    /// 口の広い鉢と土。土の高さを返す
    private func pot(_ color: RGB, radius: Float, height: Float, in e: Entity) -> Float {
        kit.form(.lathe([
            [0, 0], [radius * 0.72, 0], [radius, height], [radius * 0.90, height], [radius * 0.86, height * 0.88], [0, height * 0.88],
        ], round: 0.010, around: 40), color, .ceramic, rough: 0.45, in: e)
        kit.cylinder(radius * 0.87, 0.012, RGB(0x5B4636), at: [0, height * 0.90, 0], rough: 1, in: e)
        return height * 0.90
    }

    /// 曲がった幹から、大きな丸い葉が広がる木
    func umbellata(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, soil = pot(accent, radius: 0.165, height: 0.27, in: e)
        let trunk: [SIMD3<Float>] = [[0, soil - 0.02, 0], [0.045, 0.48, 0.02], [-0.03, 0.72, 0.01], [0.02, 0.95, -0.01], [0, 1.16, 0]]
        let twigs: [(from: SIMD3<Float>, to: SIMD3<Float>)] = [
            ([-0.03, 0.72, 0.01], [-0.17, 0.95, 0.06]), ([0.02, 0.93, -0.01], [0.17, 1.12, 0.05]), ([0, 1.05, 0], [-0.10, 1.26, -0.09]), ([0, 1.14, 0], [0.05, 1.34, 0.02]),
        ]
        kit.form(.joined([.tube(trunk, 0.017, end: 0.011)] + twigs.map { .tube([$0.from, ($0.from + $0.to) / 2 + [0, -0.015, 0], $0.to], 0.009, end: 0.006, around: 8) }),
                 RGB(0x8A7358), rough: 0.9, in: e)
        var random = SeededRandom("umbellata"), leaves: [[Sculpt]] = [[], []]
        for (i, twig) in twigs.enumerated() {
            for j in 0..<7 {
                let length = random.range(0.21...0.27), lean = random.range(0.85...1.55)
                let around = turn(Float(j) * 2 * .pi / 7 * 3 + Float(i) * 0.9 + random.unit() * 0.5, [0, 1, 0])
                let along = simd_mix(twig.from, twig.to, SIMD3<Float>(repeating: 0.55 + 0.45 * Float(j) / 6))
                leaves[(i + j) % 2].append(Kit.leaf(length: length, width: length * 0.46, lean: lean).placed(at: along, turn: around))
            }
        }
        kit.form(.joined(leaves[0]), RGB(0x7DB061), rough: 0.55, in: e)
        kit.form(.joined(leaves[1]), RGB(0x93C36F), rough: 0.55, in: e)
    }

    /// 剣のように立つ、縁の黄色い葉
    func sansevieria(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, soil = pot(accent, radius: 0.150, height: 0.26, in: e)
        func blade(_ length: Float, _ width: Float, _ lean: Float, _ thick: Float, _ shift: Float) -> Sculpt {
            .cloth(5, 14, thickness: thick, hem: 0.05) { u, v in
                // 先でとがる。少しねじれながら立つ
                let half: Float = width / 2 * (0.62 + 0.38 * Ease.smooth(0, 0.35, v)) * (1 - pow(v, 5)) + 0.0015
                let side: Float = (u * 2 - 1) * half, twist: Float = sin(v * 5 + lean * 9) * 0.22
                let out: Float = lean * v * v * length + abs(u * 2 - 1) * half * 0.35
                return [out + shift + side * sin(twist), v * length, side * cos(twist)]
            }
        }
        var random = SeededRandom("sansevieria"), rims: [Sculpt] = [], cores: [Sculpt] = []
        for i in 0..<12 {
            let ring: Float = i < 4 ? 0.030 : 0.070, length = random.range(i < 4 ? 0.52...0.62 : 0.34...0.50), width = random.range(0.052...0.066), lean = random.range(0.04...0.20)
            let around = turn(Float(i) * 2.4, [0, 1, 0]), base = around.act([ring, soil, 0])
            rims.append(blade(length, width, lean, 0.005, 0).placed(at: base, turn: around))
            cores.append(blade(length * 0.975, width * 0.66, lean, 0.010, 0.0025).placed(at: base, turn: around))
        }
        kit.form(.joined(rims), RGB(0xD8CF74), rough: 0.55, in: e)
        kit.form(.joined(cores), RGB(0x4E8562), rough: 0.55, in: e)
    }

    /// 腕を上げた柱サボテン
    func cactus(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, soil = pot(accent, radius: 0.140, height: 0.20, in: e)
        // 縦の溝がある、先の丸い柱
        func column(_ radius: Float, _ height: Float) -> Sculpt {
            .lathe([[0, 0], [radius * 0.88, 0], [radius, height * 0.5], [radius * 0.92, height - radius * 0.7], [radius * 0.55, height - radius * 0.14], [0, height]], round: radius * 0.6, around: 60) { p in
                let angle = atan2(p.z, p.x), swell: Float = 1 + 0.085 * cos(angle * 10)
                return [p.x * swell, p.y, p.z * swell]
            }
        }
        let arms: [(at: SIMD3<Float>, side: Float, tall: Float)] = [([-0.125, 0.46, 0], -1, 0.23), ([0.120, 0.38, 0.01], 1, 0.19)]
        var body: [Sculpt] = [column(0.072, 0.68).placed(at: [0, soil - 0.02, 0])]
        for arm in arms {
            body.append(.tube([[0, arm.at.y - 0.055, arm.at.z], [arm.at.x * 0.72, arm.at.y - 0.05, arm.at.z], [arm.at.x, arm.at.y - 0.02, arm.at.z], [arm.at.x, arm.at.y + 0.04, arm.at.z]], 0.036, around: 20))
            body.append(column(0.042, arm.tall).placed(at: arm.at))
        }
        kit.form(.joined(body), RGB(0x5B9A68), rough: 0.7, in: e)
        // とげ
        var thorns: [Sculpt] = []
        for row in 0..<8 { for i in 0..<10 {
            let angle: Float = Float(i) * .pi / 5, y: Float = soil + 0.05 + Float(row) * 0.064
            thorns.append(Sculpt.ball(0.0042, around: 5).placed(at: [cos(angle) * 0.0765, y, sin(angle) * 0.0765]))
        } }
        kit.form(.joined(thorns), Palette.white, in: e)
        let petals: [Sculpt] = (0..<6).map { i in
            Kit.leaf(length: 0.050, width: 0.014, lean: 0.9).placed(at: [0, soil + 0.655, 0], turn: turn(Float(i) * .pi / 3, [0, 1, 0]))
        }
        kit.form(.joined(petals), Palette.tomato.mixed(Palette.blush, 0.5), rough: 0.7, in: e)
    }

    /// 深い切れ込みの入った、大きな葉
    func monstera(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, soil = pot(accent, radius: 0.160, height: 0.24, in: e)
        // +x へ張り出し、先が垂れる葉。左右の縁が3か所ずつ切れ込む
        func blade(_ size: Float) -> Sculpt {
            .cloth(6, 36, thickness: 0.005, hem: 0.03) { u, v in
                let side: Float = u * 2 - 1, far: Float = abs(side)
                let wide: Float = pow(sin(.pi * pow(min(max(v, 0.004), 0.996), 0.60)), 0.62) * 0.56
                let cut: Float = pow(0.5 + 0.5 * cos((v - 0.31) * 2 * .pi / 0.20), 8) * Ease.smooth(0.20, 0.28, v) * (1 - Ease.smooth(0.78, 0.84, v))
                let half: Float = size * wide * (1 - 0.60 * cut)
                // 付け根は心臓形にへこみ、切れ込みは先へ向かって斜めに入る
                let along: Float = size * (v * 1.02 - 0.30 * far * far * (1 - v) * (1 - v) + 0.16 * far * v * (1 - v))
                let droop: Float = -0.42 * along * along / size + 0.16 * far * half
                return [along, droop, -side * half]
            }
        }
        var random = SeededRandom("monstera"), leaves: [[Sculpt]] = [[], []], stems: [Sculpt] = []
        for i in 0..<9 {
            let inner = i < 3, high: Float = inner ? random.range(0.56...0.66) : random.range(0.30...0.50), out: Float = inner ? 0.05 : random.range(0.12...0.17)
            let around = turn(Float(i) * 2.4 + 0.4, [0, 1, 0]), base = around.act([0.02, soil - 0.01, 0]), tip = around.act([out, soil + high, 0])
            stems.append(.tube([base, simd_mix(base, tip, [0.35, 0.55, 0.35]), tip], 0.0075, end: 0.005, around: 8))
            leaves[i % 2].append(blade(random.range(0.23...0.28)).placed(at: tip, turn: around * turn(inner ? 0.50 : 0.18, [0, 0, 1])))
        }
        kit.form(.joined(stems), RGB(0x6E9A58), rough: 0.7, in: e)
        kit.form(.joined(leaves[0]), RGB(0x3F8455), rough: 0.42, in: e)
        kit.form(.joined(leaves[1]), RGB(0x55996A), rough: 0.42, in: e)
    }
}
