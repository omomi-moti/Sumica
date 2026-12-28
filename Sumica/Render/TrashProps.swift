import RealityKit
import SwiftUI
import simd

/// 入れ物の中の1つ。量が `from` を超えると現れ、`to` で元の大きさになる
final class TrashPiece {
    let entity = Entity()
    let from: Float
    let to: Float
    private var scale: Float = 0
    private var velocity: Float = 0

    init(from: Float, to: Float? = nil) {
        self.from = from
        self.to = to ?? from
    }

    func tick(_ dt: Float, fill: Float, snap: Bool) {
        // 袋はだんだん膨らみ、びんのような物は1つずつ現れる
        let target: Float = to > from ? (fill > from ? 0.45 + 0.55 * Ease.clamp((fill - from) / (to - from)) : 0) : (fill > from ? 1 : 0)
        if snap {
            (scale, velocity) = (target, 0)
        } else {
            velocity += ((target - scale) * 210 - velocity * 17) * dt
            scale += velocity * dt
        }
        entity.isEnabled = scale > 0.02
        entity.scale = SIMD3(repeating: max(scale, 0.02))
    }
}

extension TrashKind {
    /// 床の線と、まとめた袋の口の色
    var color: RGB {
        switch self {
        case .burnable: Palette.tomato
        case .plastic: Palette.marigold
        case .bottles: Palette.teal
        case .paper: Palette.oak
        case .nonBurnable: Palette.denim
        }
    }
}

/// ガレージに置く物の形。大きさは、小さな画面でも見分けられるよう実物より大きめにしてある
struct TrashProps {
    let kit: Kit

    private static let bag = RGB(0xF4F1E8), dark = RGB(0x2E363D), cardboard = RGB(0xC99B68)

    /// 口をしばった袋
    func bag(_ size: Float, _ color: RGB, tie: RGB, in parent: Entity) {
        // 中身で張った胴から、しばった口へ向かってひだが集まる
        kit.form(.lathe([
            [0, 0], [0.34, 0], [0.49, 0.16], [0.48, 0.40], [0.34, 0.62], [0.14, 0.76], [0.065, 0.83], [0.065, 0.87], [0.11, 0.95], [0.10, 0.96], [0.03, 0.88], [0, 0.88],
        ].map { $0 * size }, round: size * 0.07, around: 72) { p in
            let tall = p.y / size, angle = atan2(p.z, p.x)
            let pleat = sin(angle * 11) * 0.055 * Ease.smooth(0.42, 0.80, tall) + sin(angle * 5 + tall * 7) * 0.022 + sin(angle * 3 - tall * 4) * 0.018
            return [p.x * (1 + pleat), p.y + sin(angle * 2) * 0.045 * size * Ease.smooth(0.88, 0.96, tall), p.z * (1 + pleat) * 0.95]
        }, color, rough: 0.42, in: parent)
        kit.form(.torus(size * 0.078, size * 0.022, around: 28), tie, at: [0, size * 0.85, 0], rough: 0.5, in: parent)
    }

    /// 出口に置く、まとめ終わった荷物
    func pack(_ kind: TrashKind, in parent: Entity) {
        switch kind {
        case .burnable: bag(0.56, Self.bag, tie: kind.color, in: parent)
        case .plastic: bag(0.56, RGB(0xFBE7B4), tie: kind.color, in: parent)
        case .bottles: bag(0.56, RGB(0xBFE0DA), tie: kind.color, in: parent)
        case .nonBurnable: bag(0.56, RGB(0xC3D1E2), tie: kind.color, in: parent)
        case .paper:
            for i in 0..<5 { sheet(i, in: parent) }
            strings(height: 0.42, in: parent)
        }
    }

    private func sheet(_ i: Int, in parent: Entity) {
        let shades = [Self.cardboard, RGB(0xE9E2D3), RGB(0xB98855), RGB(0xD9CDB6)]
        kit.box([0.60, 0.076, 0.44], shades[i % 4], at: [0, 0.042 + Float(i) * 0.082, 0], r: 0.006, rough: 0.95,
                turn: simd_quatf(angle: sin(Float(i) * 2.3) * 0.07, axis: [0, 1, 0]), in: parent)
    }

    private func strings(height: Float, in parent: Entity) {
        kit.box([0.65, height, 0.022], Palette.white, at: [0, height / 2, 0], r: 0, in: parent)
        kit.box([0.022, height, 0.49], Palette.white, at: [0, height / 2, 0], r: 0, in: parent)
    }

    /// 入れ物を `parent` に作り、中に溜まっていく物を返す
    func container(_ kind: TrashKind, in parent: Entity) -> [TrashPiece] {
        var pieces: [TrashPiece] = []
        func piece(_ from: Float, _ to: Float? = nil, at position: SIMD3<Float>, turn: simd_quatf? = nil, _ build: (Entity) -> Void) {
            let piece = TrashPiece(from: from, to: to)
            piece.entity.position = position
            if let turn { piece.entity.orientation = turn }
            build(piece.entity)
            parent.addChild(piece.entity)
            pieces.append(piece)
        }
        var random = SeededRandom("trash-" + kind.rawValue)

        switch kind {
        case .burnable:
            // ふたのない丸いごみ箱
            kit.form(.lathe([[0, 0], [0.255, 0], [0.310, 0.49], [0.340, 0.495], [0.340, 0.530], [0.300, 0.530], [0.285, 0.36], [0, 0.36]], round: 0.012, around: 64), Palette.tomato, rough: 0.45, in: parent)
            for y: Float in [0.14, 0.34] { kit.form(.torus(0.258 + y * 0.110, 0.009, around: 64), RGB(0xC9462F), at: [0, y, 0], rough: 0.45, in: parent) }
            piece(0.04, 0.45, at: [0, 0.42, 0]) { bag(0.52, Self.bag, tie: kind.color, in: $0) }
            piece(0.42, 0.75, at: [-0.36, 0, 0.30]) { bag(0.46, RGB(0xECE7DA), tie: kind.color, in: $0) }
            piece(0.70, 1.0, at: [0.38, 0, 0.27]) { bag(0.50, Self.bag, tie: kind.color, in: $0) }
            piece(1.05, 1.35, at: [0.02, 0, 0.52]) { bag(0.52, RGB(0xF0ECE0), tie: kind.color, in: $0) }
            piece(1.40, 1.8, at: [0.10, 0.80, 0.04]) { bag(0.40, Self.bag, tie: kind.color, in: $0) }

        case .plastic:
            // 口の広いかご。弁当の容器や包みが山になる
            crate([0.80, 0.34, 0.60], Palette.marigold, in: parent)
            let colors = [Palette.white, Palette.blush, Palette.tomato, RGB(0x9FD3E8), Palette.leaf, Palette.marigold, RGB(0xD8D2F2)]
            for i in 0..<30 {
                let level = Float(i) / 30, isOver = i >= 24
                // 底から積み、上へいくほど真ん中に寄せて山にする
                let spread = 1 - max(0, level - 0.4) * 0.9, layer = level * 0.58
                let x = isOver ? random.range(-0.55...0.55) : random.range(-0.32...0.32) * spread
                let z = isOver ? random.range(0.38...0.58) : random.range(-0.22...0.22) * spread
                let turn = simd_quatf(angle: random.range(0...6.28), axis: [0, 1, 0]) * simd_quatf(angle: random.range(-0.5...0.5), axis: [1, 0, 0])
                piece(0.03 + level * 1.32, at: [x, isOver ? 0.05 : 0.07 + layer, z], turn: isOver ? simd_quatf(angle: random.range(0...6.28), axis: [0, 1, 0]) : turn) { entity in
                    let color = colors[i % colors.count]
                    switch i % 3 {
                    case 0: kit.box([0.22, 0.06, 0.16], color, r: 0.02, rough: 0.35, in: entity)
                    case 1:
                        kit.cylinder(0.065, 0.12, color, rough: 0.35, in: entity)
                        kit.cylinder(0.072, 0.012, Palette.white, at: [0, 0.062, 0], rough: 0.35, in: entity)
                    default: kit.ball([0.20, 0.09, 0.15], color, rough: 0.3, in: entity)
                    }
                }
            }

        case .bottles:
            // 仕切りのある箱に、1本ずつ立てて並ぶ
            crate([0.84, 0.24, 0.62], Palette.teal, in: parent)
            for i in 0..<17 {
                let isOver = i >= 12
                let x: Float = isOver ? -0.36 + Float(i - 12) * 0.18 : -0.285 + Float(i % 4) * 0.19
                let z: Float = isOver ? 0.44 + (i.isMultiple(of: 2) ? 0.05 : 0) : -0.19 + Float(i / 4) * 0.19
                piece(isOver ? 1.05 + Float(i - 12) * 0.13 : 0.04 + Float(i) * 0.08, at: [x, isOver ? 0 : 0.03, z]) { bottle(i, in: $0) }
            }

        case .paper:
            // すのこの上に積み上がる
            for z: Float in [-0.17, 0, 0.17] { kit.box([0.76, 0.04, 0.11], Palette.oak, at: [0, 0.02, z], r: 0.008, .wood, in: parent) }
            for i in 0..<13 {
                piece(0.03 + Float(i) * 0.105, at: [0, 0.04 + Float(i) * 0.082, 0]) { entity in
                    let shades = [Self.cardboard, RGB(0xE9E2D3), RGB(0xB98855), RGB(0xD9CDB6)]
                    kit.box([random.range(0.54...0.66), 0.076, random.range(0.40...0.48)], shades[i % 4], at: [0, 0.038, 0], r: 0.006, rough: 0.95,
                            turn: simd_quatf(angle: random.range(-0.14...0.14), axis: [0, 1, 0]), in: entity)
                }
            }

        case .nonBurnable:
            crate([0.80, 0.30, 0.60], Palette.denim, in: parent)
            let lying = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
            piece(0.10, at: [-0.18, 0.10, 0.04], turn: simd_quatf(angle: 0.55, axis: [0, 0, 1])) { pan(in: $0) }
            piece(0.28, at: [0.20, 0.08, -0.08]) { kettle(in: $0) }
            piece(0.48, at: [0.02, 0.14, 0.16], turn: simd_quatf(angle: -0.62, axis: [0, 0, 1])) { umbrella(in: $0) }
            piece(0.66, at: [0.16, 0.34, 0.14], turn: simd_quatf(angle: 0.5, axis: [1, 0, 0])) { bulb(in: $0) }
            piece(0.85, at: [-0.06, 0.33, -0.12]) { radio(in: $0) }
            piece(1.10, at: [-0.34, 0.08, 0.46], turn: lying) { bulb(in: $0) }
            piece(1.30, at: [0.28, 0, 0.47]) { kettle(in: $0) }
        }
        return pieces
    }

    private func crate(_ size: SIMD3<Float>, _ color: RGB, in parent: Entity) {
        // 外側を上り、折り返した縁を越えて、内側の底まで続く1枚のかご
        let half = SIMD2(size.x, size.z) / 2, h = size.y
        let profile = Sculpt.rounded([[half.y, 0], [0.045, 0], [0.012, h - 0.045], [-0.016, h - 0.045], [-0.016, h], [0.030, h], [0.062, 0.030], [half.y, 0.030]], 0.010)
        kit.form(.loft(profile.map { .init(y: $0.y, half: half - $0.x, corner: max(0.075 - $0.x * 0.5, 0)) }, around: 64), color, rough: 0.5, in: parent)
        for side: Float in [-1, 1] {
            // 持ち手の穴
            kit.form(.pad([0.05, 0.020, 0.18], corner: 0.024, edge: 0.006), Self.dark, at: [side * (size.x / 2 - 0.020), h * 0.66, 0], turn: simd_quatf(angle: .pi / 2, axis: [0, 0, 1]), in: parent)
            for x in [-0.22, 0, 0.22] { kit.box([0.018, h * 0.66, 0.012], color.mixed(Palette.white, 0.14), at: [Float(x), h * 0.42, side * (size.z / 2 - 0.024)], r: 0.004, rough: 0.5, turn: simd_quatf(angle: side * 0.10, axis: [1, 0, 0]), in: parent) }
        }
    }

    private func bottle(_ i: Int, in parent: Entity) {
        switch i % 4 {
        case 0, 2:
            // ペットボトル
            let color = i % 4 == 0 ? RGB(0xCFE9F2) : RGB(0xBFE3C4)
            kit.form(.lathe([[0, 0.006], [0.058, 0], [0.070, 0.014], [0.070, 0.27], [0.054, 0.335], [0.026, 0.375], [0.026, 0.385], [0, 0.385]], round: 0.014, around: 32), color, rough: 0.18, in: parent)
            kit.cylinder(0.072, 0.10, i % 4 == 0 ? RGB(0x4FA3D1) : Palette.leaf, at: [0, 0.17, 0], rough: 0.5, in: parent)
            kit.cylinder(0.028, 0.035, Palette.white, at: [0, 0.395, 0], rough: 0.5, in: parent)
        case 1:
            // びん
            let color = RGB(0x7A4A2B)
            kit.form(.lathe([[0, 0], [0.062, 0], [0.062, 0.215], [0.026, 0.285], [0.024, 0.375], [0.030, 0.380], [0.030, 0.396], [0, 0.396]], round: 0.014, around: 32), color, rough: 0.12, in: parent)
            kit.cylinder(0.064, 0.09, Palette.marigold, at: [0, 0.13, 0], rough: 0.7, in: parent)
        default:
            // 缶
            kit.form(.lathe([[0, 0.006], [0.054, 0], [0.068, 0.020], [0.068, 0.188], [0.058, 0.208], [0, 0.208]], round: 0.008, around: 32), i > 7 ? Palette.tomato : Palette.denim, .metal, in: parent)
            kit.form(.lathe([[0, 0.204], [0.056, 0.206], [0.056, 0.214], [0.050, 0.214], [0.048, 0.209], [0, 0.209]], round: 0.002, around: 32), Palette.steel, .metal, in: parent)
        }
    }

    private func pan(in parent: Entity) {
        kit.form(.lathe([[0, 0], [0.155, 0], [0.190, 0.050], [0.183, 0.052], [0.150, 0.010], [0, 0.010]], round: 0.010, around: 48), Self.dark, at: [0, 0.18, -0.02], rough: 0.35, turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), in: parent)
        kit.form(.tube([[0, 0.355, 0.012], [0, 0.42, 0.024], [0, 0.63, 0.030]], 0.012, end: 0.019), Palette.walnut, .wood, in: parent)
    }

    private func kettle(in parent: Entity) {
        kit.form(.lathe([[0, 0], [0.120, 0], [0.142, 0.050], [0.125, 0.150], [0.070, 0.215], [0.066, 0.228], [0, 0.238]], round: 0.030, around: 48), Palette.steel, .metal, rough: 0.2, in: parent)
        kit.ball([0.045, 0.045, 0.045], Self.dark, at: [0, 0.255, 0], in: parent)
        kit.form(.tube([[0.115, 0.08, 0], [0.175, 0.13, 0], [0.205, 0.205, 0]], 0.025, end: 0.014), Palette.steel, .metal, rough: 0.2, in: parent)
        kit.form(.tube([[-0.095, 0.19, 0], [-0.10, 0.30, 0], [0, 0.355, 0], [0.095, 0.30, 0], [0.085, 0.20, 0]], 0.012), Self.dark, in: parent)
    }

    private func umbrella(in parent: Entity) {
        kit.add(kit.cone(height: 0.50, radius: 0.065), Palette.moss, at: [0, 0.32, 0], rough: 0.7, turn: simd_quatf(angle: .pi, axis: [1, 0, 0]), in: parent)
        kit.cylinder(0.012, 0.20, Palette.walnut, at: [0, 0.64, 0], in: parent)
        kit.ball([0.09, 0.05, 0.05], Palette.walnut, at: [0.03, 0.74, 0], in: parent)
    }

    private func bulb(in parent: Entity) {
        kit.form(.lathe([[0, 0.05], [0.030, 0.05], [0.036, 0.075], [0.068, 0.125], [0.048, 0.180], [0, 0.192]], round: 0.022, around: 32), RGB(0xFFF3CF), rough: 0.15, in: parent)
        kit.form(.lathe([[0, 0], [0.018, 0], [0.032, 0.012], [0.029, 0.021], [0.034, 0.030], [0.030, 0.039], [0.034, 0.048], [0.032, 0.060], [0, 0.060]], round: 0.004, around: 28), Palette.steel, .metal, in: parent)
    }

    private func radio(in parent: Entity) {
        kit.box([0.28, 0.18, 0.11], Palette.blush, at: [0, 0.09, 0], r: 0.025, rough: 0.5, in: parent)
        kit.cylinder(0.055, 0.012, Self.dark, at: [-0.06, 0.09, 0.058], turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), in: parent)
        kit.cylinder(0.006, 0.20, Palette.steel, at: [0.11, 0.26, 0], rough: 0.2, in: parent)
    }

    // MARK: - 収集車

    /// -x へ向かって走る。後ろ（+x 側）の口に袋を積む
    func truck(in parent: Entity) -> [Entity] {
        let body = Palette.teal, white = Palette.white
        kit.box([2.10, 0.12, 0.78], Self.dark, at: [0.02, 0.27, 0], r: 0.03, in: parent)
        // 運転席
        kit.box([0.60, 0.70, 0.86], white, at: [-0.76, 0.66, 0], r: 0.09, rough: 0.35, in: parent)
        kit.box([0.04, 0.30, 0.70], RGB(0x3B5566), at: [-1.055, 0.79, 0], r: 0.015, rough: 0.1, in: parent)
        kit.box([0.62, 0.09, 0.88], body, at: [-0.76, 0.47, 0], r: 0.02, rough: 0.4, in: parent)
        for z: Float in [-1, 1] {
            kit.box([0.30, 0.27, 0.02], RGB(0x3B5566), at: [-0.78, 0.80, z * 0.43], r: 0.008, rough: 0.1, in: parent)
            kit.ball([0.05, 0.10, 0.10], RGB(0xFFF1C2), at: [-1.06, 0.45, z * 0.30], rough: 0.2, in: parent)
        }
        // 荷台
        kit.box([1.16, 0.86, 0.88], body, at: [0.16, 0.78, 0], r: 0.12, rough: 0.4, in: parent)
        kit.box([1.18, 0.10, 0.90], white, at: [0.16, 0.70, 0], r: 0.02, rough: 0.4, in: parent)
        // 積み込み口
        kit.box([0.36, 0.74, 0.84], body.mixed(Palette.ink, 0.25), at: [0.86, 0.68, 0], r: 0.06, rough: 0.5, in: parent)
        kit.box([0.03, 0.44, 0.66], Self.dark, at: [1.035, 0.66, 0], r: 0.01, rough: 1, in: parent)
        for z: Float in [-1, 1] { kit.ball([0.05, 0.07, 0.09], Palette.tomato, at: [1.04, 0.36, z * 0.33], rough: 0.2, in: parent) }
        // 緑の葉の印
        kit.ball([0.26, 0.34, 0.02], Palette.white, at: [0.16, 0.86, 0.441], rough: 0.6, turn: simd_quatf(angle: -0.6, axis: [0, 0, 1]), in: parent)

        var wheels: [Entity] = []
        for x: Float in [-0.70, 0.52] {
            for z: Float in [-1, 1] {
                let wheel = Entity()
                wheel.position = [x, 0.19, z * 0.38]
                let turn = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                kit.cylinder(0.19, 0.14, Self.dark, r: 0.034, rough: 0.9, turn: turn, in: wheel)
                kit.cylinder(0.09, 0.15, Palette.steel, r: 0.014, .metal, turn: turn, in: wheel)
                kit.box([0.04, 0.15, 0.156], Palette.white, r: 0, in: wheel)
                parent.addChild(wheel)
                wheels.append(wheel)
            }
        }
        return wheels
    }
}
