import Foundation
import RealityKit
import simd

/// 形違いの家具。同じ `FurnitureFamily` の、もとの形を変えたもの。
/// 同じ色の部品は `Sculpt.joined` でまとめ、1つの家具あたりの部品を少なくする
extension FurnitureBuilder {
    // MARK: - 部品

    private func knobs(_ points: [SIMD3<Float>], radius: Float = 0.013) -> Sculpt {
        .joined(points.map { Sculpt.ball(radius, around: 14).placed(at: $0) })
    }

    /// 先が細くなる脚を4本
    private func legs(_ half: SIMD2<Float>, height: Float, splay: Float = 1.05, thin: Float = 0.012, thick: Float = 0.020) -> [Sculpt] {
        [SIMD2<Float>(1, 1), [-1, 1], [-1, -1], [1, -1]].map { side in
            let p = half * side
            return .tube([[p.x * splay, thin, p.y * splay], [p.x, height, p.y]], thin, end: thick, isSmooth: false)
        }
    }

    /// 開いたノートパソコン。画面は +z を向く
    private func laptop(_ f: Furniture, at p: SIMD3<Float>, angle: Float = 0) {
        let e = Entity()
        e.position = p
        e.orientation = turn(angle, [0, 1, 0])
        f.entity.addChild(e)
        let lean = turn(-0.30, [1, 0, 0]), hinge = SIMD3<Float>(0, 0.012, -0.10)
        kit.form(.joined([
            .block([0.31, 0.014, 0.21], r: 0.006, at: [0, 0.007, 0]), .block([0.31, 0.205, 0.009], r: 0.004, at: hinge + lean.act([0, 0.103, 0]), turn: lean),
        ]), Palette.steel, .metal, in: e)
        kit.box([0.27, 0.004, 0.10], Palette.ink, at: [0, 0.014, -0.025], r: 0.002, rough: 0.6, in: e)
        let screen = kit.box([0.29, 0.182, 0.004], RGB(0x5E7F95), at: hinge + lean.act([0, 0.105, 0.005]), r: 0.001, rough: 0.25, turn: lean, in: e)
        lamp(f, screen, at: p + [0, 0.12, 0.10], color: RGB(0x9CC8E8), intensity: 300)
    }

    private func cup(_ color: RGB, at p: SIMD3<Float>, in e: Entity) {
        kit.form(vessel(radius: 0.036, height: 0.085, wall: 0.005), color, at: p, .ceramic, in: e)
    }

    // MARK: - 机と椅子

    func writingDesk(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.72
        var wood = legs([0.45, 0.20], height: top - 0.03)
        wood.append(.block([1.00, 0.028, 0.50], r: 0.010, at: [0, top, 0]))
        wood.append(.block([0.94, 0.095, 0.43], r: 0.008, at: [0, top - 0.060, 0]))
        // 奥に立てた小さな棚
        wood.append(.block([0.98, 0.235, 0.014], r: 0.005, at: [0, top + 0.1275, -0.238]))
        wood.append(.block([0.98, 0.016, 0.15], r: 0.005, at: [0, top + 0.24, -0.165]))
        for x: Float in [-0.482, 0, 0.482] { wood.append(.block([0.016, 0.225, 0.14], r: 0.005, at: [x, top + 0.1225, -0.165])) }
        kit.form(.joined(wood), accent, .wood, in: e)
        let fronts: [Sculpt] = [Float(-0.235), 0.235].map { .block([0.445, 0.072, 0.014], r: 0.005, at: [$0, top - 0.060, 0.219]) }
        kit.form(.joined(fronts), accent.mixed(Palette.white, 0.30), .wood, in: e)
        kit.form(knobs([[-0.235, top - 0.060, 0.234], [0.235, top - 0.060, 0.234]]), Palette.marigold.mixed(Palette.walnut, 0.3), .metal, in: e)
        var random = SeededRandom("writing")
        books(from: 0.06, to: 0.28, at: [0, top + 0.014, -0.165], tall: 0.12...0.17, deep: 0.11, &random, in: e)
        kit.plant(height: 0.24, leaves: 8, pot: Palette.white, seed: "writing", in: e, at: [-0.34, top + 0.248, -0.165])
        laptop(f, at: [-0.05, top + 0.014, 0.08])
        cup(Palette.tomato, at: [0.42, top + 0.014, 0.12], in: e)
        surface(f, 0, 0.05, w: 0.94, d: 0.34, y: top + 0.015)
    }

    func standingDesk(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.74, y = top + 0.016
        kit.form(.pad([1.20, 0.030, 0.60], corner: 0.05, edge: 0.009), accent, at: [0, top, 0], .wood, in: e)
        var frame: [Sculpt] = [.block([0.84, 0.040, 0.05], r: 0.006, at: [0, top - 0.04, -0.04])]
        for x: Float in [-0.42, 0.42] {
            frame.append(.block([0.075, 0.44, 0.055], r: 0.008, at: [x, 0.24, -0.04]))
            frame.append(.block([0.058, 0.30, 0.040], r: 0.006, at: [x, 0.58, -0.04]))
            frame.append(.block([0.080, 0.030, 0.56], r: 0.012, at: [x, 0.018, 0]))
            frame.append(.block([0.060, 0.022, 0.50], r: 0.006, at: [x, top - 0.026, 0]))
        }
        kit.form(.joined(frame), Palette.white, rough: 0.4, in: e)
        // 昇降の操作盤
        kit.box([0.11, 0.020, 0.040], Palette.ink, at: [0.40, top - 0.024, 0.285], r: 0.005, rough: 0.4, in: e)
        // 2枚の画面を、少し内側へ向ける
        let tilts: [(x: Float, turn: simd_quatf)] = [(-0.275, turn(0.20, [0, 1, 0])), (0.275, turn(-0.20, [0, 1, 0]))]
        let middle: Float = y + 0.30
        kit.form(.joined(tilts.map { .block([0.53, 0.315, 0.022], r: 0.008, at: [$0.x, middle, -0.13], turn: $0.turn) }), Palette.ink, rough: 0.4, in: e)
        let screens = kit.form(.joined(tilts.map { tilt in
            .block([0.505, 0.290, 0.004], r: 0.002, at: SIMD3<Float>(tilt.x, middle, -0.13) + tilt.turn.act([0, 0, 0.0115]), turn: tilt.turn)
        }), RGB(0x5E7F95), rough: 0.25, in: e)
        lamp(f, screens, at: [0, middle, 0.1], color: RGB(0x9CC8E8), intensity: 600)
        kit.form(.joined([
            .tube([[0, y, -0.22], [0, y + 0.31, -0.22]], 0.016, isSmooth: false), .tube([[-0.27, middle, -0.145], [-0.10, middle + 0.01, -0.215], [0.10, middle + 0.01, -0.215], [0.27, middle, -0.145]], 0.013),
            .block([0.10, 0.012, 0.10], r: 0.005, at: [0, y + 0.006, -0.22]),
        ]), Palette.steel, .metal, in: e)
        kit.form(.pad([0.70, 0.005, 0.27], corner: 0.02, edge: 0.002), Palette.denim.mixed(Palette.ink, 0.35), at: [0.04, y + 0.002, 0.14], .fabric, in: e)
        keyboard(at: [-0.05, y + 0.005, 0.14], in: e)
        kit.form(.pad([0.058, 0.028, 0.095], corner: 0.028, edge: 0.018, crown: 0.006), Palette.white, at: [0.26, y + 0.018, 0.07], rough: 0.5, in: e)
        cup(Palette.marigold, at: [0.50, y, 0.19], in: e)
        surface(f, w: 1.12, d: 0.52, y: y)
    }

    /// 細い棒を並べた背の椅子。机に向けて置くので、背は +z
    func woodChair(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var wood = legs([0.135, 0.13], height: 0.43, splay: 1.42, thin: 0.012, thick: 0.018)
        wood.append(.pad([0.43, 0.036, 0.42], corner: 0.17, edge: 0.014, crown: 0.004).placed(at: [0, 0.445, 0]))
        for x: Float in [-0.163, 0.163] { wood.append(.tube([[x, 0.19, -0.155], [x, 0.19, 0.155]], 0.009, isSmooth: false)) }
        wood.append(.tube([[-0.163, 0.19, 0], [0.163, 0.19, 0]], 0.009, isSmooth: false))
        // 座面から立ち上がり、頭の高さで丸く回る枠
        wood.append(.tube([
            [-0.165, 0.455, 0.135], [-0.192, 0.62, 0.172], [-0.175, 0.77, 0.200], [-0.105, 0.868, 0.218], [0, 0.898, 0.224],
            [0.105, 0.868, 0.218], [0.175, 0.77, 0.200], [0.192, 0.62, 0.172], [0.165, 0.455, 0.135],
        ], 0.012))
        for i in 0..<6 {
            let x: Float = (Float(i) - 2.5) * 0.050, top: Float = 0.892 - 2.9 * x * x
            wood.append(.tube([[x * 0.86, 0.455, 0.158], [x * 1.05, top, 0.221]], 0.0065, isSmooth: false, around: 8))
        }
        kit.form(.joined(wood), Palette.oak, .wood, in: e)
        kit.form(Self.pillow([0.34, 0.065, 0.33], pinch: 0.02), accent, at: [0, 0.484, -0.015], .fabric, in: e)
    }

    func gamingChair(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        casters(in: e)
        kit.form(.pad([0.42, 0.10, 0.48], corner: 0.10, edge: 0.040, crown: 0.012, fine: true), Palette.ink, at: [0, 0.465, -0.01], .fabric, in: e)
        let upright = turn(0.14, [1, 0, 0]) * turn(-.pi / 2, [1, 0, 0])
        // 肩で張り出し、腰でくびれる背もたれ
        func waist(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let up: Float = p.z / 0.40, shoulder: Float = exp(-(up - 0.35) * (up - 0.35) * 9), wide: Float = 0.80 + 0.26 * shoulder - 0.12 * max(0, up)
            return [p.x * wide, p.y + 0.9 * p.x * p.x, p.z]
        }
        kit.form(.pad([0.48, 0.085, 0.80], corner: 0.13, edge: 0.036, crown: 0.008, fine: true, bend: waist), Palette.ink, at: [0, 0.87, 0.215], .fabric, turn: upright, in: e)
        // 差し色の縁。座面と背の両脇を包む
        var sides: [Sculpt] = []
        for x: Float in [-1, 1] {
            sides.append(.pad([0.105, 0.125, 0.46], corner: 0.05, edge: 0.045, crown: 0.008).placed(at: [x * 0.228, 0.475, -0.005]))
            sides.append(.pad([0.085, 0.080, 0.62], corner: 0.040, edge: 0.035, crown: 0.006) { p in
                let up: Float = (p.z + 0.02) / 0.40, shoulder: Float = exp(-(up - 0.35) * (up - 0.35) * 9)
                return [p.x + x * 0.055 * shoulder, p.y, p.z]
            }.placed(at: SIMD3<Float>(0, 0.87, 0.215) + upright.act([x * 0.182, 0.042, -0.01]), turn: upright))
        }
        kit.form(.joined(sides), accent, .fabric, in: e)
        kit.form(.joined([
            .pad([0.24, 0.075, 0.12], corner: 0.05, edge: 0.035, crown: 0.010).placed(at: [0, 1.125, 0.180], turn: upright),
            .pad([0.27, 0.080, 0.15], corner: 0.05, edge: 0.035, crown: 0.010).placed(at: [0, 0.665, 0.115], turn: upright),
        ]), accent.mixed(Palette.white, 0.15), .fabric, in: e)
        var arms: [Sculpt] = []
        for x: Float in [-0.302, 0.302] {
            arms.append(.pad([0.072, 0.030, 0.26], corner: 0.032, edge: 0.012).placed(at: [x, 0.675, -0.02]))
            arms.append(.tube([[x, 0.665, 0.02], [x, 0.50, 0.02], [x * 0.72, 0.415, 0.02]], 0.017))
        }
        kit.form(.joined(arms), Palette.ink, rough: 0.5, in: e)
    }

    func stool(_ f: Furniture, _ accent: RGB) {
        var wood = legs([0.085, 0.085], height: 0.415, splay: 1.42, thin: 0.012, thick: 0.018)
        wood.append(.lathe([[0, 0], [0.150, 0], [0.165, 0.018], [0.160, 0.034], [0, 0.026]], round: 0.012, around: 48).placed(at: [0, 0.408, 0]))
        wood.append(Sculpt.torus(0.150, 0.0075, around: 40).placed(at: [0, 0.17, 0]))
        kit.form(.joined(wood), accent, .wood, in: f.entity)
        surface(f, w: 0.22, d: 0.22, y: 0.436)
    }

    // MARK: - 棚

    func cubeShelf(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, cell: Float = 0.365, board: Float = 0.020, d: Float = 0.30
        let w: Float = cell * 3 + board, h: Float = cell * 2 + board, base: Float = 0.018
        var boards: [Sculpt] = []
        for i in 0...3 { boards.append(.block([board, h, d], r: 0.005, at: [(Float(i) - 1.5) * cell, base + h / 2, 0])) }
        for i in 0...2 { boards.append(.block([w, board, d], r: 0.005, at: [0, base + board / 2 + Float(i) * cell, 0])) }
        boards.append(.block([w - 0.01, h - 0.01, 0.008], r: 0.002, at: [0, base + h / 2, -d / 2 + 0.010]))
        kit.form(.joined(boards), accent, .wood, in: e)
        func floor(_ column: Int, _ row: Int) -> SIMD3<Float> { [(Float(column) - 1) * cell, base + board + Float(row) * cell, 0.01] }
        // 布の引き出し
        for (column, row, color) in [(0, 0, Palette.teal), (2, 1, Palette.blush), (1, 0, Palette.stone)] {
            let p = floor(column, row)
            kit.form(.pad([cell - 0.045, 0.30, 0.27], corner: 0.022, edge: 0.012), color, at: p + [0, 0.150, 0], .fabric, in: e)
            kit.form(.tube([[-0.045, 0.17, 0.133], [-0.030, 0.155, 0.148], [0.030, 0.155, 0.148], [0.045, 0.17, 0.133]].map { $0 + p }, 0.007), Palette.walnut, rough: 0.8, in: e)
        }
        var random = SeededRandom("cube")
        books(from: -0.155, to: 0.09, at: floor(0, 1), tall: 0.19...0.29, &random, in: e)
        books(from: -0.155, to: 0.02, at: floor(2, 0), tall: 0.19...0.29, &random, in: e)
        kit.form(vessel(radius: 0.035, height: 0.20, wall: 0.006, base: 0.080, round: 0.04), Palette.marigold, at: floor(1, 1) + [-0.05, 0, 0], .ceramic, in: e)
        kit.form(.lathe([[0, 0], [0.052, 0], [0.060, 0.05], [0.040, 0.10], [0, 0.11]], round: 0.02), Palette.white, at: floor(1, 1) + [0.09, 0, 0.03], .ceramic, in: e)
        let top = base + h
        // 写真立てと鉢
        kit.box([0.17, 0.21, 0.016], Palette.walnut, at: [-0.32, top + 0.105, -0.04], r: 0.005, .wood, turn: turn(-0.16, [1, 0, 0]), in: e)
        kit.box([0.135, 0.175, 0.004], Palette.denim.mixed(Palette.white, 0.35), at: [-0.32, top + 0.106, -0.030], r: 0.001, turn: turn(-0.16, [1, 0, 0]), in: e)
        kit.plant(height: 0.36, leaves: 11, pot: Palette.tomato, seed: "cube", in: e, at: [0.34, top, 0])
        surface(f, w: w - 0.05, d: d - 0.05, y: top + 0.002)
    }

    /// 壁に立てかける、下ほど奥行きのある棚
    func ladderShelf(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, h: Float = 1.50, lean: Float = 0.225
        let back: Float = -0.195, tilt = turn(-lean, [1, 0, 0])
        func front(_ y: Float) -> Float { 0.185 - y * tan(lean) }
        var wood: [Sculpt] = []
        for x: Float in [-0.302, 0.302] {
            wood.append(.block([0.026, h / cos(lean), 0.042], r: 0.007, at: [x, h / 2 + 0.006, front(h / 2)], turn: tilt))
        }
        let shelves: [Float] = [0.14, 0.45, 0.76, 1.06, 1.34]
        for y in shelves {
            let edge = front(y) + 0.012, deep = edge - back
            wood.append(.block([0.578, 0.018, deep], r: 0.005, at: [0, y, (edge + back) / 2]))
            wood.append(.block([0.578, 0.040, 0.012], r: 0.004, at: [0, y + 0.016, back + 0.006]))
        }
        kit.form(.joined(wood), accent, .wood, in: e)
        func on(_ shelf: Int, _ x: Float) -> SIMD3<Float> { [x, shelves[shelf] + 0.009, (front(shelves[shelf]) + back) / 2] }
        var random = SeededRandom("ladder")
        books(from: -0.24, to: 0.0, at: on(1, 0), tall: 0.18...0.25, &random, in: e)
        books(from: 0.06, to: 0.22, at: on(2, 0), tall: 0.17...0.22, deep: 0.15, &random, in: e)
        kit.form(.pad([0.24, 0.15, 0.24], corner: 0.05, edge: 0.03), RGB(0xD9B88C), at: on(0, -0.14) + [0, 0.075, 0], .fabric, in: e)
        kit.form(.pad([0.20, 0.11, 0.20], corner: 0.04, edge: 0.03), Palette.stone, at: on(0, 0.13) + [0, 0.055, 0], .fabric, in: e)
        kit.form(vessel(radius: 0.040, height: 0.13, wall: 0.005, base: 0.055, round: 0.02), Palette.teal, at: on(2, -0.15), .ceramic, in: e)
        kit.plant(height: 0.24, leaves: 8, pot: Palette.white, seed: "ladder", in: e, at: on(3, 0.13))
        cup(Palette.marigold, at: on(3, -0.13), in: e)
        kit.box([0.12, 0.15, 0.012], Palette.white, at: on(4, 0.02) + [0, 0.077, -0.01], r: 0.004, turn: turn(-0.14, [1, 0, 0]), in: e)
        kit.box([0.095, 0.125, 0.004], Palette.blush, at: on(4, 0.02) + [0, 0.078, -0.002], r: 0.001, turn: turn(-0.14, [1, 0, 0]), in: e)
    }

    // MARK: - ソファ

    /// 右側が前へ伸びて、足を伸ばせるソファ
    func couchSofa(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, light = accent.mixed(Palette.white, 0.12)
        kit.form(.joined([
            .pad([1.74, 0.19, 0.78], corner: 0.07, edge: 0.03).placed(at: [0, 0.205, -0.255]), .pad([0.80, 0.19, 1.26], corner: 0.07, edge: 0.03).placed(at: [0.47, 0.206, 0]),
        ]), accent.mixed(Palette.ink, 0.08), .fabric, in: e)
        let back = Sculpt.pad([1.74, 0.48, 0.20], corner: 0.09, edge: 0.07, fine: true) { p in [p.x, p.y, p.z * (1 - 0.35 * (p.y + 0.24)) - 0.08 * (p.y + 0.24)] }
        let arm = Sculpt.pad([0.16, 0.36, 0.80], corner: 0.075, edge: 0.07, fine: true) { p in [p.x * (1 + 0.10 * p.y), p.y - 0.06 * max(0, p.z), p.z] }
        kit.form(.joined([back.placed(at: [0, 0.49, -0.53]), arm.placed(at: [-0.815, 0.34, -0.245]), arm.placed(at: [0.815, 0.34, -0.245])]), accent, .fabric, in: e)
        let lean = turn(1.33, [1, 0, 0])
        kit.form(.joined([
            .pad([0.80, 0.16, 0.66], corner: 0.07, edge: 0.055, crown: 0.028, fine: true).placed(at: [-0.33, 0.370, -0.155]),
            .pad([0.66, 0.16, 1.10], corner: 0.07, edge: 0.055, crown: 0.028, fine: true).placed(at: [0.405, 0.370, 0.065]),
            .pad([0.74, 0.15, 0.34], corner: 0.09, edge: 0.065, crown: 0.030, fine: true).placed(at: [-0.35, 0.595, -0.40], turn: lean),
            .pad([0.70, 0.15, 0.34], corner: 0.09, edge: 0.065, crown: 0.030, fine: true).placed(at: [0.385, 0.595, -0.40], turn: lean),
        ]), light, .fabric, in: e)
        kit.form(Self.pillow([0.36, 0.15, 0.36]), Palette.marigold, at: [-0.56, 0.60, -0.23], .fabric, turn: turn(0.22, [0, 0, 1]) * turn(1.12, [1, 0, 0]), in: e)
        kit.form(Self.pillow([0.32, 0.13, 0.32]), Palette.white, at: [0.55, 0.59, -0.23], .fabric, turn: turn(-0.18, [0, 0, 1]) * turn(1.08, [1, 0, 0]), in: e)
        let feet: [SIMD2<Float>] = [[-0.80, -0.56], [0.80, -0.56], [-0.80, 0.08], [0.14, 0.56], [0.80, 0.56]]
        kit.form(.joined(feet.map { .tube([[$0.x, 0.013, $0.y], [$0.x, 0.12, $0.y]], 0.016, end: 0.024, isSmooth: false) }), Palette.walnut, .wood, in: e)
        surface(f, -0.30, -0.13, w: 0.76, d: 0.46, y: 0.45)
        surface(f, 0.405, 0.12, w: 0.56, d: 0.92, y: 0.45)
    }

    /// 木の肘掛けの1人用
    func armchair(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var wood: [Sculpt] = []
        for x: Float in [-0.325, 0.325] {
            wood.append(.tube([[x, 0.013, 0.31], [x, 0.30, 0.275], [x, 0.535, 0.262]], 0.013, end: 0.019, isSmooth: false))
            wood.append(.tube([[x, 0.013, -0.33], [x, 0.30, -0.265], [x, 0.565, -0.245]], 0.013, end: 0.019, isSmooth: false))
            // 手を置く所だけ平たく広がる
            wood.append(.pad([0.066, 0.026, 0.62], corner: 0.030, edge: 0.011) { p in [p.x * (0.62 + 0.60 * Ease.smooth(-0.20, 0.22, p.z)), p.y - 0.045 * p.z + 0.10 * p.z * p.z, p.z] }
                .placed(at: [x, 0.560, 0.005]))
            wood.append(.block([0.026, 0.050, 0.56], r: 0.009, at: [x * 0.93, 0.285, 0], turn: turn(0.07, [1, 0, 0])))
        }
        wood.append(.block([0.62, 0.050, 0.026], r: 0.009, at: [0, 0.300, 0.255]))
        wood.append(.block([0.62, 0.050, 0.026], r: 0.009, at: [0, 0.265, -0.245]))
        // 背もたれを支える横木
        for i in 0..<4 {
            let t = Float(i) / 3
            wood.append(.tube([[-0.29, 0.36 + 0.40 * t, -0.250 - 0.095 * t], [0.29, 0.36 + 0.40 * t, -0.250 - 0.095 * t]], 0.011, isSmooth: false))
        }
        for x: Float in [-0.285, 0.285] { wood.append(.tube([[x, 0.28, -0.232], [x, 0.80, -0.355]], 0.015, isSmooth: false)) }
        kit.form(.joined(wood), Palette.walnut, .wood, in: e)
        kit.form(.joined([
            .pad([0.565, 0.15, 0.56], corner: 0.07, edge: 0.055, crown: 0.028, fine: true).placed(at: [0, 0.385, 0.03], turn: turn(0.06, [1, 0, 0])),
            .pad([0.555, 0.14, 0.48], corner: 0.08, edge: 0.060, crown: 0.028, fine: true).placed(at: [0, 0.625, -0.215], turn: turn(1.34, [1, 0, 0])),
        ]), accent, .fabric, in: e)
        surface(f, 0, 0.06, w: 0.44, d: 0.40, y: 0.46)
    }

    /// 床に近い、丸くてもこもこのソファ
    func lowSofa(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        // 毛足のある布。細かいふくらみを全体にまぶす
        func nap(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let a: Float = sin(p.x * 61 + p.y * 23) * sin(p.z * 57 - p.y * 31), b: Float = sin(p.x * 97 - p.z * 41) * sin(p.y * 83 + p.x * 19)
            return p * (1 + (a + b) * 0.006)
        }
        let seat = Sculpt.pad([1.34, 0.27, 0.76], corner: 0.30, edge: 0.105, crown: 0.020, fine: true) { nap([$0.x, $0.y, $0.z]) }
        // 背は両端が前へ回り込む
        let back = Sculpt.pad([1.36, 0.36, 0.27], corner: 0.134, edge: 0.125, crown: 0.02, fine: true) { p in
            let end: Float = abs(p.x) / 0.68, wrap: Float = end * end * end
            return nap([p.x, p.y - 0.10 * wrap, p.z + 0.26 * wrap])
        }
        kit.form(.joined([seat.placed(at: [0, 0.145, 0.03]), back.placed(at: [0, 0.385, -0.245])]), accent, .fabric, in: e)
        kit.form(Self.pillow([0.36, 0.15, 0.36]), Palette.moss, at: [-0.33, 0.43, -0.06], .fabric, turn: turn(0.20, [0, 0, 1]) * turn(1.10, [1, 0, 0]), in: e)
        kit.form(.pad([0.34, 0.13, 0.20], corner: 0.09, edge: 0.06, crown: 0.015, fine: true), Palette.blush, at: [0.30, 0.355, -0.02], .fabric, turn: turn(0.6, [1, 0, 0]), in: e)
        surface(f, 0, 0.12, w: 0.92, d: 0.38, y: 0.285)
    }

    // MARK: - テーブルとクッション

    func kotatsu(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        // 天板の下から広がり、床で波打つ布団
        func spread(_ profile: [SIMD2<Float>]) -> Sculpt {
            .lathe(profile, round: 0.05, around: 112) { p in
                let out = simd_length(SIMD2(p.x, p.z)), low: Float = Ease.smooth(0.34, 0.52, out), angle = atan2(p.z, p.x)
                let wave: Float = sin(angle * 9) * 0.6 + sin(angle * 14 + 1.3) * 0.4
                let swell: Float = 1 + wave * 0.050 * low
                return [p.x * swell, p.y + wave * 0.010 * low * Ease.smooth(0.02, 0.10, p.y), p.z * swell]
            }
        }
        kit.form(spread([[0, 0.008], [0.540, 0.008], [0.552, 0.040], [0.470, 0.070], [0.405, 0.16], [0.375, 0.32], [0.340, 0.375], [0, 0.375]]), accent, .fabric, in: e)
        // 裾にのぞく裏地
        kit.form(spread([[0, 0.004], [0.552, 0.004], [0.558, 0.018], [0.532, 0.024], [0, 0.024]]), accent.mixed(Palette.white, 0.75), .fabric, in: e)
        kit.cylinder(0.375, 0.034, Palette.walnut, at: [0, 0.394, 0], r: 0.012, .wood, in: e)
        let y: Float = 0.411
        // かごに盛ったみかん
        kit.form(.lathe([[0, 0], [0.050, 0], [0.098, 0.045], [0.092, 0.048], [0.046, 0.010], [0, 0.009]], round: 0.008, around: 36), RGB(0xC49E6E), at: [0.09, y, -0.07], rough: 0.9, in: e)
        let oranges: [SIMD3<Float>] = [[-0.036, 0.042, -0.022], [0.038, 0.042, -0.018], [0, 0.042, 0.040], [0.002, 0.082, 0]]
        kit.form(.joined(oranges.map { Sculpt.ball(0.036, around: 16).placed(at: SIMD3<Float>(0.09, y, -0.07) + $0) }), RGB(0xF29A35), rough: 0.55, in: e)
        cup(Palette.teal, at: [-0.14, y, 0.05], in: e)
        surface(f, w: 0.52, d: 0.52, y: y)
    }

    func squareTable(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var wood = legs([0.40, 0.19], height: 0.345, splay: 1.04, thin: 0.013, thick: 0.020)
        wood.append(.pad([0.92, 0.030, 0.50], corner: 0.06, edge: 0.010).placed(at: [0, 0.352, 0]))
        wood.append(.pad([0.80, 0.016, 0.38], corner: 0.03, edge: 0.006).placed(at: [0, 0.140, 0]))
        kit.form(.joined(wood), accent, .wood, in: e)
        // 棚の雑誌、上の花瓶とリモコン
        kit.box([0.22, 0.020, 0.29], Palette.tomato, at: [-0.18, 0.159, 0], r: 0.004, in: e)
        kit.box([0.21, 0.018, 0.28], Palette.white, at: [-0.17, 0.178, 0.005], r: 0.004, turn: turn(0.12, [0, 1, 0]), in: e)
        kit.form(vessel(radius: 0.022, height: 0.12, wall: 0.004, base: 0.045, round: 0.03), Palette.teal, at: [0.30, 0.367, -0.08], .ceramic, in: e)
        kit.box([0.042, 0.014, 0.15], Palette.ink, at: [-0.26, 0.374, 0.05], r: 0.006, rough: 0.5, turn: turn(0.4, [0, 1, 0]), in: e)
        surface(f, w: 0.80, d: 0.40, y: 0.368)
    }

    func floorCushion(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.pad([0.55, 0.15, 0.55], corner: 0.04, edge: 0.055, crown: 0.030, fine: true) { p in
            // 真ん中を綴じてへこませ、四隅をとがらせる
            let n = simd_clamp(SIMD2(p.x, p.z) / 0.275, [-1, -1], [1, 1]), far: Float = simd_length(SIMD2(p.x, p.z))
            let puff: Float = ((1 - n.x * n.x * n.x * n.x) * (1 - n.y * n.y * n.y * n.y)).squareRoot(), dent: Float = 1 - 0.42 * exp(-far * far / 0.0040)
            return [p.x * (1 - 0.04 * (1 - n.y * n.y)), p.y * (0.26 + 0.74 * puff) * (p.y > 0 ? dent : 0.75), p.z * (1 - 0.04 * (1 - n.x * n.x))]
        }, accent, at: [0, 0.058, 0], .fabric, in: e)
        let threads: [Sculpt] = [Float(0.4), 0.4 + .pi / 2].map { .block([0.090, 0.010, 0.010], r: 0.004, at: [0, 0.104, 0], turn: turn($0, [0, 1, 0])) }
        kit.form(.joined(threads), Palette.white, in: e)
        // 四隅の房
        let corners: [SIMD2<Float>] = [[1, 1], [-1, 1], [-1, -1], [1, -1]]
        kit.form(.joined(corners.map { side in
            .tube([[side.x * 0.262, 0.045, side.y * 0.262], [side.x * 0.288, 0.018, side.y * 0.288]], 0.006, end: 0.012, isSmooth: false)
        }), Palette.marigold, .fabric, in: e)
        surface(f, w: 0.36, d: 0.36, y: 0.125)
    }

    /// 太い毛糸で編んだ、丸いクッション
    func pouf(_ f: Furniture, _ accent: RGB) {
        let rows = 11, around = 128
        let profile: [SIMD2<Float>] = (0...(rows * 5)).map { i in
            let a: Float = Float(i) / Float(rows * 5) * .pi
            return [pow(sin(a), 0.62) * 0.232, 0.155 - cos(a) * 0.150]
        }
        kit.form(.lathe(profile, round: 0, around: around) { p in
            let out = simd_length(SIMD2(p.x, p.z)), angle = atan2(p.z, p.x)
            let up: Float = acos(simd_clamp((0.155 - p.y) / 0.150, -1, 1)) / .pi * Float(rows)
            // 縦に並ぶ編み目。段ごとにふくらむ
            let stitch: Float = abs(sin(angle * 16)), row: Float = abs(sin(up * .pi))
            let bump: Float = 0.011 * stitch * (0.55 + 0.45 * row) * Ease.smooth(0.03, 0.12, out)
            let swell: Float = 1 + bump / max(out, 0.03)
            return [p.x * swell, p.y + 0.004 * row * (p.y > 0.155 ? 1 : 0), p.z * swell]
        }, accent, .fabric, in: f.entity)
        surface(f, w: 0.28, d: 0.28, y: 0.300)
    }

    // MARK: - テレビ

    func tvBoard(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var wood = legs([0.76, 0.13], height: 0.09, splay: 1.02)
        for y: Float in [0.075, 0.352] { wood.append(.block([1.70, 0.022, 0.38], r: 0.007, at: [0, y, 0])) }
        for x: Float in [-0.839, 0.839] { wood.append(.block([0.022, 0.28, 0.38], r: 0.007, at: [x, 0.213, 0])) }
        wood.append(.block([1.66, 0.26, 0.012], r: 0.003, at: [0, 0.213, -0.170]))
        // 両脇は細い桟を並べた引き戸、真ん中は開けて機器を置く
        for side: Float in [-1, 1] { for i in 0..<15 { wood.append(.block([0.018, 0.250, 0.014], r: 0.004, at: [side * (0.300 + Float(i) * 0.0375), 0.213, 0.170])) } }
        for x: Float in [-0.285, 0.285] { wood.append(.block([0.018, 0.255, 0.33], r: 0.005, at: [x, 0.213, 0])) }
        kit.form(.joined(wood), accent, .wood, in: e)
        // 桟のすき間と、真ん中の奥の暗がり
        kit.form(.joined([
            .block([0.55, 0.25, 0.006], r: 0.002, at: [-0.56, 0.213, 0.154]), .block([0.55, 0.25, 0.006], r: 0.002, at: [0.56, 0.213, 0.154]), .block([0.55, 0.25, 0.006], r: 0.002, at: [0, 0.213, -0.158]),
        ]), accent.mixed(Palette.ink, 0.45), in: e)
        kit.box([0.30, 0.055, 0.22], Palette.white, at: [0.06, 0.115, 0.05], r: 0.012, rough: 0.4, in: e)
        kit.box([1.26, 0.72, 0.026], Palette.ink, at: [0, 0.775, -0.06], r: 0.010, rough: 0.35, in: e)
        let screen = kit.box([1.235, 0.695, 0.004], RGB(0x3D5366), at: [0, 0.775, -0.046], r: 0.001, rough: 0.2, in: e)
        lamp(f, screen, at: [0, 0.75, 0.35], color: RGB(0x8FB9DC), intensity: 800)
        let feet: [Sculpt] = [Float(-0.40), 0.40].map { .tube([[$0 - 0.02, 0.370, 0.07], [$0, 0.425, -0.05], [$0 - 0.02, 0.370, -0.15]], 0.009) }
        kit.form(.joined(feet + [.pad([0.72, 0.055, 0.075], corner: 0.026, edge: 0.018).placed(at: [0, 0.391, 0.09])]), Palette.ink, rough: 0.6, in: e)
        kit.form(vessel(radius: 0.030, height: 0.20, wall: 0.005, base: 0.055, round: 0.04), Palette.white, at: [0.74, 0.363, 0], .ceramic, in: e)
        kit.plant(height: 0.30, leaves: 10, pot: Palette.tomato, seed: "tv", in: e, at: [-0.74, 0.363, 0])
        surface(f, 0, 0.09, w: 1.56, d: 0.16, y: 0.363)
    }

    /// 壁に掛けたように見える、背の高いテレビ台
    func wallTV(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.joined([
            .pad([0.62, 0.020, 0.36], corner: 0.03, edge: 0.008).placed(at: [0, 0.014, 0]), .block([0.34, 1.22, 0.032], r: 0.010, at: [0, 0.63, -0.140]),
            .pad([0.48, 0.018, 0.24], corner: 0.02, edge: 0.007).placed(at: [0, 0.50, -0.015]),
        ]), accent, .wood, in: e)
        kit.box([1.04, 0.60, 0.028], Palette.ink, at: [0, 1.06, -0.095], r: 0.010, rough: 0.35, in: e)
        let screen = kit.box([1.015, 0.575, 0.004], RGB(0x3D5366), at: [0, 1.06, -0.080], r: 0.001, rough: 0.2, in: e)
        lamp(f, screen, at: [0, 1.0, 0.3], color: RGB(0x8FB9DC), intensity: 700)
        // 棚に置いたゲーム機とコントローラー
        kit.form(.pad([0.23, 0.045, 0.15], corner: 0.014, edge: 0.008), Palette.white, at: [-0.08, 0.532, -0.03], rough: 0.4, in: e)
        kit.form(.pad([0.11, 0.028, 0.068], corner: 0.028, edge: 0.012, crown: 0.004) { p in [p.x, p.y, p.z + 6 * p.x * p.x] }, Palette.tomato, at: [0.13, 0.524, 0.02], rough: 0.5, turn: turn(0.3, [0, 1, 0]), in: e)
        kit.form(vessel(radius: 0.10, height: 0.17, wall: 0.008, base: 0.085, round: 0.02), RGB(0xD9B88C), at: [0.17, 0.024, 0.06], .fabric, in: e)
    }

    // MARK: - 明かり

    func arcLamp(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.lathe([[0, 0], [0.145, 0], [0.145, 0.045], [0, 0.045]], round: 0.012, around: 48), Palette.stone.mixed(Palette.white, 0.45), at: [-0.38, 0.004, 0], .ceramic, in: e)
        kit.form(.tube([
            [-0.38, 0.05, 0], [-0.405, 0.50, 0], [-0.395, 0.95, 0], [-0.31, 1.33, 0], [-0.12, 1.555, 0], [0.11, 1.60, 0], [0.29, 1.52, 0], [0.365, 1.42, 0],
        ], 0.0115), Palette.marigold.mixed(Palette.walnut, 0.35), .metal, in: e)
        kit.form(shade(top: 0.045, bottom: 0.170, height: 0.155), accent, at: [0.370, 1.250, 0], rough: 0.5, in: e)
        let bulb = kit.ball([0.10, 0.09, 0.10], RGB(0xFFF4DF), at: [0.370, 1.285, 0], rough: 0.4, in: e)
        lamp(f, bulb, at: [0.370, 1.18, 0.05], color: RGB(0xFFC27E), intensity: 9000)
    }

    /// 和紙を細い骨に張った、背の高い明かり
    func paperLamp(_ f: Furniture) {
        let e = f.entity, ribs = 20, h: Float = 0.96
        let rings: [Sculpt.Ring] = (0...(ribs * 4)).map { i in
            let t = Float(i) / Float(ribs * 4), step: Float = (t * Float(ribs)).truncatingRemainder(dividingBy: 1)
            // 骨と骨の間で、紙が少しへこむ
            let half: Float = 0.120 + 0.018 * sin(t * .pi * 3 - 0.6) - 0.0055 * sin(step * .pi)
            return .init(y: 0.055 + h * t, half: [half, half], corner: half * 0.62)
        }
        let caps: (Sculpt.Ring, Sculpt.Ring) = (.init(y: 0.055, half: [0.002, 0.002], corner: 0.002), .init(y: 0.055 + h, half: [0.002, 0.002], corner: 0.002))
        let paper = kit.form(.loft([caps.0] + rings + [caps.1], around: 44), RGB(0xFFF4DD), rough: 1, in: e)
        lamp(f, paper, at: [0, 0.62, 0.24], color: RGB(0xFFC27E), intensity: 8000)
        kit.form(.joined(legs([0.095, 0.095], height: 0.07, splay: 1.25, thin: 0.007, thick: 0.007)), Palette.ink, rough: 0.5, in: e)
    }

    func tripodLamp(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var wood: [Sculpt] = (0..<3).map { i in
            let around = turn(Float(i) * 2 * .pi / 3 + 0.95, [0, 1, 0])
            return .tube([around.act([0.245, 0.013, 0]), around.act([0.030, 1.10, 0])], 0.012, end: 0.017, isSmooth: false)
        }
        wood.append(.lathe([[0, 0], [0.052, 0], [0.052, 0.040], [0, 0.040]], round: 0.010).placed(at: [0, 1.075, 0]))
        kit.form(.joined(wood), Palette.oak, .wood, in: e)
        let cover = kit.form(shade(top: 0.170, bottom: 0.205, height: 0.25), accent, at: [0, 1.135, 0], .fabric, in: e)
        lamp(f, cover, at: [0, 1.06, 0.05], color: RGB(0xFFC27E), intensity: 9000)
    }

    // MARK: - ベッド

    /// 床に敷いた布団
    func futon(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.pad([1.98, 0.095, 0.88], corner: 0.07, edge: 0.040, crown: 0.010, fine: true) { p in
            // 三つ折りの折り目
            let fold: Float = exp(-pow((abs(p.x) - 0.33) / 0.018, 2))
            return [p.x, p.y - (p.y > 0 ? 0.018 * fold : 0), p.z]
        }, Palette.white, at: [0.01, 0.050, 0], .fabric, in: e)
        bedding(f, accent, top: 0.092, width: 0.88, drop: 0.080, cushion: nil)
    }

    /// 下に引き出し、頭に棚のあるベッド
    func storageBed(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.47
        let wood: [Sculpt] = [
            .block([1.92, 0.26, 0.86], r: 0.012, at: [0.07, 0.165, 0]), .block([1.86, 0.05, 0.80], r: 0.006, at: [0.06, 0.026, 0]),
            // 頭側の棚。真ん中がくぼんでいる
            .block([0.15, 0.62, 0.90], r: 0.010, at: [-0.965, 0.325, 0]), .block([0.15, 0.022, 0.90], r: 0.007, at: [-0.965, 0.860, 0]), .block([0.020, 0.24, 0.88], r: 0.005, at: [-1.030, 0.745, 0]),
            .block([0.15, 0.24, 0.022], r: 0.007, at: [-0.965, 0.745, -0.439]), .block([0.15, 0.24, 0.022], r: 0.007, at: [-0.965, 0.745, 0.439]),
        ]
        kit.form(.joined(wood), Palette.walnut, .wood, in: e)
        let fronts: [Float] = [-0.56, 0.07, 0.70]
        kit.form(.joined(fronts.map { .block([0.605, 0.205, 0.014], r: 0.006, at: [$0, 0.170, 0.434]) }), Palette.walnut.mixed(Palette.white, 0.16), .wood, in: e)
        kit.form(knobs(fronts.map { [$0, 0.205, 0.446] }, radius: 0.014), Palette.marigold.mixed(Palette.walnut, 0.3), .metal, in: e)
        kit.form(.pad([1.88, 0.18, 0.84], corner: 0.07, edge: 0.045, crown: 0.008), Palette.white, at: [0.07, top - 0.09, 0], .fabric, in: e)
        bedding(f, accent, top: top, width: 0.88)
        // 棚の小さな明かりと本
        var random = SeededRandom("headboard")
        let shelf = Entity()
        shelf.position = [-0.965, 0.636, 0]
        shelf.orientation = turn(.pi / 2, [0, 1, 0])
        e.addChild(shelf)
        books(from: -0.38, to: -0.18, at: .zero, tall: 0.13...0.18, deep: 0.10, &random, in: shelf)
        let globe = kit.ball([0.11, 0.105, 0.11], RGB(0xFFF4DF), at: [0.29, 0.053, 0], rough: 0.4, in: shelf)
        lamp(f, globe, at: [-0.80, 0.80, -0.29], color: RGB(0xFFBE78), intensity: 4500)
        cup(Palette.teal, at: [0.05, 0, 0], in: shelf)
    }

    /// 細い鉄の枠のベッド。下に箱をしまえる
    func pipeBed(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.52
        var frame: [Sculpt] = []
        func arch(_ x: Float, _ height: Float) {
            frame.append(.tube([
                [x, 0.014, -0.415], [x, height * 0.55, -0.415], [x, height - 0.06, -0.415], [x, height - 0.012, -0.395], [x, height, -0.33], [x, height, 0], [x, height, 0.33], [x, height - 0.012, 0.395],
                [x, height - 0.06, 0.415], [x, height * 0.55, 0.415], [x, 0.014, 0.415],
            ], 0.015))
        }
        arch(-1.0, 0.94)
        arch(1.0, 0.66)
        for z: Float in [-0.415, 0.415] { frame.append(.tube([[-1.0, 0.345, z], [1.0, 0.345, z]], 0.014, isSmooth: false)) }
        for (x, high) in [(Float(-1.0), Float(0.94)), (1.0, 0.66)] {
            frame.append(.tube([[x, 0.345, -0.415], [x, 0.345, 0.415]], 0.013, isSmooth: false))
            for z: Float in [-0.21, 0, 0.21] { frame.append(.tube([[x, 0.345, z], [x, high, z]], 0.008, isSmooth: false, around: 8)) }
        }
        kit.form(.joined(frame), Palette.white, rough: 0.35, in: e)
        kit.form(.pad([1.93, 0.165, 0.79], corner: 0.07, edge: 0.045, crown: 0.008), Palette.white, at: [0, top - 0.083, 0], .fabric, in: e)
        bedding(f, accent, top: top, width: 0.82, drop: 0.14)
        // 下にしまった箱
        let boxes: [Float] = [-0.52, 0, 0.52]
        kit.form(.joined(boxes.map { .pad([0.44, 0.20, 0.60], corner: 0.03, edge: 0.016).placed(at: [$0, 0.108, 0.05]) }), Palette.stone.mixed(Palette.white, 0.5), rough: 0.5, in: e)
        kit.form(.joined(boxes.map { .pad([0.46, 0.026, 0.62], corner: 0.03, edge: 0.010).placed(at: [$0, 0.216, 0.05]) }), Palette.denim, rough: 0.5, in: e)
    }

    // MARK: - 小さな台と、服の収納

    func nightstand(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.50
        kit.form(.joined(legs([0.165, 0.135], height: 0.14, splay: 1.10) + [.block([0.42, 0.36, 0.36], r: 0.012, at: [0, 0.32, 0])]), accent, .wood, in: e)
        let fronts: [Float] = [0.237, 0.403]
        kit.form(.joined(fronts.map { .block([0.385, 0.150, 0.014], r: 0.006, at: [0, $0, 0.180]) }), accent.mixed(Palette.white, 0.30), .wood, in: e)
        kit.form(knobs(fronts.map { [0, $0, 0.194] }), Palette.marigold.mixed(Palette.walnut, 0.3), .metal, in: e)
        // きのこ形のランプ
        kit.form(.lathe([[0, 0], [0.060, 0], [0.056, 0.012], [0.022, 0.040], [0.022, 0.13], [0, 0.13]], round: 0.012), Palette.white, at: [-0.08, top, -0.04], .ceramic, in: e)
        let cap = kit.form(.lathe([[0, 0], [0.105, 0], [0.108, 0.020], [0.080, 0.080], [0, 0.102]], round: 0.03, around: 44), RGB(0xFFF4DF), at: [-0.08, top + 0.115, -0.04], rough: 0.4, in: e)
        lamp(f, cap, at: [-0.08, top + 0.28, 0.02], color: RGB(0xFFBE78), intensity: 6500)
        kit.box([0.13, 0.022, 0.18], Palette.denim, at: [0.11, top + 0.011, 0.04], r: 0.004, turn: turn(0.25, [0, 1, 0]), in: e)
        cup(Palette.blush, at: [0.11, top + 0.022, 0.03], in: e)
        surface(f, w: 0.36, d: 0.30, y: top)
    }

    /// ソファやベッドへ差し込める、横から見てコの字のテーブル
    func cTable(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, h: Float = 0.60
        kit.form(.joined([Float(-0.13), 0.13].map { z in
            .tube([[0.21, 0.016, z], [-0.12, 0.016, z], [-0.195, 0.020, z], [-0.21, 0.060, z], [-0.21, 0.30, z], [-0.21, h - 0.055, z], [-0.195, h - 0.016, z], [-0.12, h - 0.012, z], [0.20, h - 0.012, z]], 0.011)
        } + [.tube([[0.21, 0.016, -0.13], [0.21, 0.016, 0.13]], 0.011, isSmooth: false)]), Palette.ink, rough: 0.4, in: e)
        kit.form(.pad([0.46, 0.020, 0.34], corner: 0.03, edge: 0.008), accent, at: [0, h + 0.008, 0], .wood, in: e)
        let y = h + 0.018
        kit.box([0.17, 0.010, 0.24], Palette.ink, at: [0.08, y + 0.005, 0.01], r: 0.004, rough: 0.3, turn: turn(0.18, [0, 1, 0]), in: e)
        cup(Palette.white, at: [-0.12, y, -0.05], in: e)
        surface(f, w: 0.38, d: 0.26, y: y)
    }

    func chest(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 0.80
        kit.form(.joined(legs([0.34, 0.15], height: 0.12, splay: 1.05) + [.block([0.78, 0.68, 0.39], r: 0.012, at: [0, 0.45, 0]), .block([0.80, 0.022, 0.42], r: 0.008, at: [0, top - 0.010, 0])]), accent, .wood, in: e)
        var fronts: [Sculpt] = [], pulls: [SIMD3<Float>] = []
        for x: Float in [-0.186, 0.186] {
            fronts.append(.block([0.362, 0.140, 0.014], r: 0.006, at: [x, 0.700, 0.196]))
            pulls.append([x, 0.700, 0.210])
        }
        for row in 0..<3 {
            let y: Float = 0.212 + Float(row) * 0.165
            fronts.append(.block([0.734, 0.155, 0.014], r: 0.006, at: [0, y, 0.196]))
            pulls += [[-0.19, y, 0.210], [0.19, y, 0.210]]
        }
        kit.form(.joined(fronts), accent.mixed(Palette.white, 0.28), .wood, in: e)
        kit.form(knobs(pulls), Palette.walnut, .wood, in: e)
        // 丸い鏡と小物
        let facing = turn(.pi / 2 - 0.12, [1, 0, 0]), center = SIMD3<Float>(-0.17, top + 0.185, -0.10)
        kit.form(.lathe([[0, 0], [0.165, 0], [0.165, 0.018], [0, 0.018]], round: 0.007, around: 48), Palette.walnut, at: center, .wood, turn: facing, in: e)
        kit.form(.lathe([[0, 0], [0.148, 0], [0.148, 0.004], [0, 0.004]], round: 0.001, around: 48), RGB(0xC6DCE4), at: center + facing.act([0, 0.0165, 0]), rough: 0.05, turn: facing, in: e)
        kit.form(.lathe([[0, 0], [0.026, 0], [0.030, 0.045], [0.010, 0.066], [0.010, 0.085], [0, 0.085]], round: 0.010, around: 28), Palette.blush, at: [0.10, top, 0.03], .ceramic, in: e)
        kit.form(.lathe([[0, 0], [0.020, 0], [0.022, 0.060], [0.009, 0.074], [0.009, 0.092], [0, 0.092]], round: 0.008, around: 28), Palette.teal, at: [0.17, top, -0.02], .ceramic, in: e)
        kit.plant(height: 0.26, leaves: 9, pot: Palette.white, seed: "chest", in: e, at: [0.29, top, -0.04])
        surface(f, w: 0.72, d: 0.34, y: top)
    }

    func wardrobe(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, h: Float = 1.60
        kit.form(.joined([
            .block([0.82, h - 0.10, 0.50], r: 0.012, at: [0, h / 2 + 0.035, -0.010]), .block([0.84, 0.030, 0.54], r: 0.010, at: [0, h - 0.010, 0]), .block([0.78, 0.09, 0.46], r: 0.006, at: [0, 0.050, -0.015]),
        ]), accent, .wood, in: e)
        // 縁より一段くぼんだ扉
        var rims: [Sculpt] = [], panels: [Sculpt] = []
        for x: Float in [-0.2025, 0.2025] {
            panels.append(.block([0.330, 1.090, 0.010], r: 0.003, at: [x, 0.955, 0.2405]))
            for side: Float in [-1, 1] { rims.append(.block([0.050, 1.180, 0.020], r: 0.006, at: [x + side * 0.1725, 0.955, 0.247])) }
            for y: Float in [0.390, 0.955, 1.520] { rims.append(.block([0.300, 0.050, 0.020], r: 0.006, at: [x, y, 0.247])) }
        }
        rims.append(.block([0.795, 0.220, 0.020], r: 0.007, at: [0, 0.235, 0.247]))
        kit.form(.joined(rims), accent.mixed(Palette.white, 0.16), .wood, in: e)
        kit.form(.joined(panels), accent.mixed(Palette.white, 0.32), .wood, in: e)
        let pulls: [Sculpt] = [Float(-0.030), 0.030].map { .tube([[$0, 0.90, 0.262], [$0, 1.02, 0.262]], 0.007, isSmooth: false) }
        kit.form(.joined(pulls + [knobs([[-0.18, 0.235, 0.264], [0.18, 0.235, 0.264]])]), Palette.marigold.mixed(Palette.walnut, 0.3), .metal, in: e)
        surface(f, w: 0.74, d: 0.44, y: h + 0.006)
    }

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
}
