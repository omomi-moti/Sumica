import Foundation
import RealityKit
import simd

/// 棚・服・靴をしまう家具の形違い
extension FurnitureBuilder {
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

    /// 針金を渡した棚板を、4本の柱で支える棚
    func steelRack(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, half: SIMD2<Float> = [0.425, 0.150], shelves: [Float] = [0.16, 0.56, 0.96, 1.33, 1.70]
        var metal: [Sculpt] = [], feet: [Sculpt] = []
        for x: Float in [-half.x, half.x] { for z: Float in [-half.y, half.y] {
            metal.append(.tube([[x, 0.03, z], [x, 1.745, z]], 0.012, isSmooth: false))
            feet.append(Sculpt.lathe([[0, 0], [0.020, 0], [0.020, 0.012], [0.013, 0.045], [0, 0.045]], round: 0.004, around: 20).placed(at: [x, 0, z]))
        } }
        for y in shelves {
            for z: Float in [-half.y, half.y] { for drop: Float in [0, 0.028] { metal.append(.tube([[-half.x, y - drop, z], [half.x, y - drop, z]], 0.0045, isSmooth: false, around: 6)) } }
            for x: Float in [-half.x, half.x] { for drop: Float in [0, 0.028] { metal.append(.tube([[x, y - drop, -half.y], [x, y - drop, half.y]], 0.0045, isSmooth: false, around: 6)) } }
            for i in 1..<18 {
                let x: Float = -half.x + 0.85 * Float(i) / 18
                metal.append(.block([0.005, 0.005, 0.30], r: 0.002, at: [x, y, 0]))
            }
        }
        kit.form(.joined(metal), Palette.steel, .metal, in: e)
        kit.form(.joined(feet), Palette.ink, in: e)
        // いちばん上だけ、物を置けるように板を敷く
        kit.box([0.83, 0.014, 0.285], Palette.oak, at: [0, 1.710, 0], r: 0.005, .wood, in: e)
        func on(_ shelf: Int, _ x: Float) -> SIMD3<Float> { [x, shelves[shelf] + 0.005, 0] }
        // ふたつきの箱
        var boxes: [Sculpt] = [], lids: [Sculpt] = [], tags: [Sculpt] = []
        for (shelf, x) in [(0, Float(-0.205)), (0, 0.205), (2, 0.205)] {
            let p = on(shelf, x)
            boxes.append(.pad([0.36, 0.21, 0.27], corner: 0.03, edge: 0.012).placed(at: p + [0, 0.105, 0]))
            lids.append(.pad([0.38, 0.030, 0.29], corner: 0.03, edge: 0.010).placed(at: p + [0, 0.222, 0]))
            tags.append(.block([0.10, 0.055, 0.004], r: 0.002, at: p + [0, 0.125, 0.136]))
        }
        kit.form(.joined(boxes), accent, rough: 0.5, in: e)
        kit.form(.joined(lids), accent.mixed(Palette.white, 0.35), rough: 0.5, in: e)
        kit.form(.joined(tags), Palette.white, in: e)
        var random = SeededRandom("rack")
        books(from: -0.39, to: -0.06, at: on(1, 0), tall: 0.20...0.30, &random, in: e)
        // たたんだ布、段ボール、鉢
        for (i, color) in [Palette.white, Palette.blush, Palette.stone].enumerated() {
            kit.form(.pad([0.27, 0.062, 0.24], corner: 0.03, edge: 0.026, crown: 0.004), color, at: on(1, 0.20) + [Float(i % 2) * 0.008, 0.032 + Float(i) * 0.060, 0], .fabric, in: e)
        }
        kit.box([0.26, 0.17, 0.24], RGB(0xCFA877), at: on(2, -0.22) + [0, 0.085, 0], r: 0.004, rough: 0.95, turn: turn(0.06, [0, 1, 0]), in: e)
        kit.box([0.262, 0.172, 0.045], RGB(0xE4CFA6), at: on(2, -0.22) + [0, 0.085, 0], r: 0.004, rough: 0.6, turn: turn(0.06, [0, 1, 0]), in: e)
        kit.plant(height: 0.27, leaves: 9, pot: Palette.white, seed: "rack", in: e, at: on(3, -0.26))
        kit.form(vessel(radius: 0.080, height: 0.15, wall: 0.006, base: 0.068, round: 0.012), Palette.marigold, at: on(3, 0.02), .ceramic, in: e)
        kit.form(vessel(radius: 0.060, height: 0.20, wall: 0.006, base: 0.048, round: 0.012), Palette.teal, at: on(3, 0.25), .ceramic, in: e)
        surface(f, w: 0.80, d: 0.27, y: 1.717)
    }

    /// 下が扉、上に器を並べた食器棚
    func cupboard(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, counter: Float = 0.74, top: Float = 1.52, back: Float = -0.045
        var wood: [Sculpt] = [
            .block([0.74, 0.07, 0.33], r: 0.005, at: [0, 0.036, -0.015]), .block([0.78, 0.655, 0.36], r: 0.008, at: [0, 0.395, -0.010]), .block([0.80, 0.028, 0.40], r: 0.009, at: [0, counter - 0.012, 0]),
            .block([0.80, 0.026, 0.31], r: 0.008, at: [0, top - 0.013, back]), .block([0.76, 0.77, 0.010], r: 0.003, at: [0, 1.120, -0.186]),
        ]
        for x: Float in [-0.375, 0.375] { wood.append(.block([0.024, 0.77, 0.29], r: 0.006, at: [x, 1.120, back])) }
        let shelves: [Float] = [1.075, 1.300]
        for y in shelves { wood.append(.block([0.73, 0.018, 0.27], r: 0.005, at: [0, y, back])) }
        kit.form(.joined(wood), accent, .wood, in: e)
        var fronts: [Sculpt] = [], pulls: [SIMD3<Float>] = []
        for x: Float in [-0.193, 0.193] {
            fronts.append(.block([0.376, 0.135, 0.014], r: 0.006, at: [x, 0.640, 0.174]))
            fronts.append(.block([0.376, 0.475, 0.014], r: 0.006, at: [x, 0.325, 0.174]))
            pulls += [[x, 0.640, 0.189], [x * 0.24, 0.420, 0.189]]
        }
        kit.form(.joined(fronts), accent.mixed(Palette.white, 0.45), .wood, in: e)
        kit.form(knobs(pulls), Palette.walnut, .wood, in: e)
        // 重ねた皿と鉢、伏せた湯のみ
        let plate = Sculpt.lathe([[0, 0], [0.050, 0], [0.090, 0.012], [0.088, 0.015], [0.048, 0.005], [0, 0.005]], round: 0.004, around: 28)
        let bowl = vessel(radius: 0.066, height: 0.052, wall: 0.005, base: 0.034, round: 0.016, around: 24)
        let low: Float = shelves[0] + 0.009, high: Float = shelves[1] + 0.009
        kit.form(.joined((0..<4).map { plate.placed(at: [-0.245, low + Float($0) * 0.009, back + 0.01]) }), Palette.white, .ceramic, in: e)
        kit.form(.joined((0..<3).map { bowl.placed(at: [-0.02, low + Float($0) * 0.020, back + 0.02]) }), Palette.denim, .ceramic, in: e)
        kit.form(.joined((0..<2).map { bowl.placed(at: [0.225, low + Float($0) * 0.020, back + 0.02]) }), Palette.marigold, .ceramic, in: e)
        let glass = vessel(radius: 0.032, height: 0.078, wall: 0.004, base: 0.028)
        kit.form(.joined((0..<3).map { glass.placed(at: [-0.285 + Float($0) * 0.085, high, back + 0.03]) }), RGB(0xBFDDE2), rough: 0.12, in: e)
        // 立てて飾った大皿
        let upright = turn(.pi / 2 - 0.16, [1, 0, 0])
        kit.form(.lathe([[0, 0], [0.055, 0], [0.092, 0.012], [0.090, 0.016], [0.052, 0.005], [0, 0.005]], round: 0.004, around: 44), Palette.teal, at: [0.215, high + 0.092, back - 0.06], .ceramic, turn: upright, in: e)
        cup(Palette.tomato, at: [0.045, high, back + 0.03], in: e)
        // 台の上のトースターと、豆のびん
        kit.form(.pad([0.27, 0.175, 0.155], corner: 0.045, edge: 0.035), Palette.tomato, at: [-0.175, counter + 0.095, 0.0], rough: 0.3, in: e)
        kit.form(.joined([Float(-0.026), 0.026].map { .block([0.19, 0.010, 0.022], r: 0.004, at: [-0.175, counter + 0.180, $0]) }), Palette.ink, in: e)
        kit.box([0.020, 0.024, 0.030], Palette.ink, at: [-0.030, counter + 0.115, 0], r: 0.006, in: e)
        let jar = Sculpt.lathe([[0, 0], [0.042, 0], [0.044, 0.095], [0.034, 0.112], [0, 0.112]], round: 0.010, around: 32), lid = Sculpt.lathe([[0, 0.110], [0.038, 0.110], [0.038, 0.132], [0, 0.132]], round: 0.005, around: 32)
        kit.form(.joined([Float(0.12), 0.225].map { jar.placed(at: [$0, counter + 0.002, -0.03]) }), RGB(0xE6D3AE), rough: 0.25, in: e)
        kit.form(.joined([Float(0.12), 0.225].map { lid.placed(at: [$0, counter + 0.002, -0.03]) }), Palette.walnut, .wood, in: e)
        surface(f, 0, back, w: 0.74, d: 0.27, y: top)
    }

    // MARK: - 服の収納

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

    /// 重ねて使う、樹脂の引き出し
    func drawerCase(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, frame = Palette.white.mixed(Palette.stone, 0.18)
        var shell: [Sculpt] = [.block([0.78, 0.030, 0.42], r: 0.010, at: [0, 0.863, 0]), .block([0.74, 0.79, 0.008], r: 0.003, at: [0, 0.465, -0.196])]
        for x: Float in [-0.380, 0, 0.380] { shell.append(.block([0.018, 0.79, 0.40], r: 0.005, at: [x, 0.465, 0])) }
        for row in 0...4 { shell.append(.block([0.76, 0.014, 0.40], r: 0.004, at: [0, 0.068 + Float(row) * 0.196, 0])) }
        kit.form(.joined(shell), frame, rough: 0.4, in: e)
        var drawers: [Sculpt] = [], grips: [Sculpt] = []
        for x: Float in [-0.190, 0.190] { for row in 0..<4 {
            // 右上の1つだけ、少し開いている
            let y: Float = 0.166 + Float(row) * 0.196, pull: Float = x > 0 && row == 3 ? 0.030 : 0
            drawers.append(.pad([0.352, 0.170, 0.385], corner: 0.020, edge: 0.012).placed(at: [x, y, 0.004 + pull]))
            grips.append(.pad([0.130, 0.024, 0.024], corner: 0.011, edge: 0.009).placed(at: [x, y + 0.045, 0.200 + pull]))
        } }
        kit.form(.joined(drawers), accent.mixed(Palette.white, 0.35), rough: 0.3, in: e)
        kit.form(.joined(grips), Palette.white, rough: 0.4, in: e)
        kit.form(.joined([Float(-0.33), 0.33].flatMap { x in [Float(-0.15), 0.15].map { Sculpt.ball(0.030, around: 18).placed(at: [x, 0.030, $0]) } }), Palette.ink, rough: 0.5, in: e)
        // 上にたたんだ服
        for (i, color) in [Palette.denim, Palette.white].enumerated() {
            kit.form(.pad([0.26, 0.050, 0.27], corner: 0.03, edge: 0.022, crown: 0.004), color, at: [-0.20, 0.903 + Float(i) * 0.048, 0], .fabric, turn: turn(Float(i) * 0.08, [0, 1, 0]), in: e)
        }
        kit.form(.pad([0.15, 0.085, 0.15], corner: 0.07, edge: 0.010), RGB(0xD9B88C), at: [0.20, 0.921, 0.01], .wood, in: e)
        kit.form(.pad([0.158, 0.022, 0.158], corner: 0.074, edge: 0.009), RGB(0xC49E6E), at: [0.20, 0.968, 0.01], .wood, in: e)
        surface(f, w: 0.72, d: 0.36, y: 0.878)
    }

    /// 姿見の横に、服を掛けられる棒がついた物
    func mirrorRack(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, center: Float = -0.165, z: Float = 0.055
        var wood: [Sculpt] = []
        for x: Float in [-0.335, 0.005] { wood.append(.block([0.028, 1.56, 0.030], r: 0.008, at: [x, 0.820, z])) }
        for y: Float in [0.110, 1.590] { wood.append(.block([0.368, 0.034, 0.030], r: 0.008, at: [center, y, z])) }
        for x: Float in [-0.335, 0.335] { wood.append(.block([0.034, 0.030, 0.44], r: 0.010, at: [x, 0.018, 0])) }
        wood.append(.block([0.026, 1.52, 0.026], r: 0.008, at: [0.335, 0.780, z]))
        wood.append(.block([0.034, 0.11, 0.030], r: 0.008, at: [-0.335, 0.075, z]))
        wood.append(.tube([[0.005, 1.500, z], [0.335, 1.500, z]], 0.012, isSmooth: false))
        wood.append(.block([0.330, 0.018, 0.24], r: 0.006, at: [0.170, 0.150, 0]))
        wood.append(.block([0.330, 0.026, 0.022], r: 0.006, at: [0.170, 0.135, z]))
        kit.form(.joined(wood), Palette.oak, .wood, in: e)
        kit.box([0.325, 1.462, 0.010], RGB(0xC6DCE4), at: [center, 0.850, z + 0.006], r: 0.003, rough: 0.05, in: e)
        kit.box([0.330, 1.466, 0.010], Palette.walnut, at: [center, 0.850, z - 0.006], r: 0.003, .wood, in: e)
        var hooks: [Sculpt] = []
        for (i, color) in [accent, Palette.white, Palette.denim].enumerated() {
            let tall: Float = [0.72, 0.58, 0.66][i], x: Float = 0.075 + Float(i) * 0.092
            kit.form(garment(tall, seed: Float(i) + 2), color, at: [x, 1.455 - tall, z], .fabric, turn: turn(Float(i - 1) * 0.07, [0, 1, 0]), in: e)
            hooks.append(.tube([[x, 1.44, z], [x, 1.485, z + 0.004], [x, 1.510, z + 0.015], [x, 1.522, z], [x, 1.510, z - 0.015]], 0.0035, around: 6))
        }
        kit.form(.joined(hooks), Palette.steel, .metal, in: e)
        // 棒の先に掛けた帽子と、棚の箱
        kit.box([0.22, 0.11, 0.18], accent.mixed(Palette.white, 0.45), at: [0.165, 0.214, 0.0], r: 0.012, in: e)
        kit.box([0.23, 0.028, 0.19], accent.mixed(Palette.white, 0.65), at: [0.165, 0.273, 0.0], r: 0.009, in: e)
        surface(f, 0.165, 0, w: 0.20, d: 0.16, y: 0.287)
    }

    /// かごを2段のせた、車輪つきの枠
    func laundryWagon(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        var frame: [Sculpt] = [], wheels: [Sculpt] = []
        for x: Float in [-0.195, 0.195] {
            frame.append(.tube([[x, 0.060, -0.150], [x, 0.80, -0.150], [x, 0.850, -0.120], [x, 0.850, 0.120], [x, 0.80, 0.150], [x, 0.060, 0.150]], 0.009))
            for z: Float in [-0.150, 0.150] {
                wheels.append(Sculpt.lathe([[0, -0.010], [0.025, -0.010], [0.025, 0.010], [0, 0.010]], round: 0.004, around: 24).placed(at: [x, 0.026, z], turn: turn(.pi / 2, [0, 0, 1])))
                frame.append(.block([0.024, 0.030, 0.030], r: 0.006, at: [x, 0.058, z]))
            }
        }
        for (y, z) in [(Float(0.090), Float(-0.150)), (0.090, 0.150), (0.560, -0.150), (0.560, 0.150), (0.850, -0.120)] { frame.append(.tube([[-0.195, y, z], [0.195, y, z]], 0.008, isSmooth: false)) }
        kit.form(.joined(frame), Palette.white, rough: 0.35, in: e)
        kit.form(.joined(wheels), Palette.ink, in: e)
        // 口の広いかご。深いほうが下
        func bin(_ tall: Float) -> Sculpt {
            .loft([
                .init(y: 0, half: [0.002, 0.002], corner: 0.002), .init(y: 0, half: [0.150, 0.118], corner: 0.040), .init(y: 0.012, half: [0.158, 0.126], corner: 0.045), .init(y: tall - 0.018, half: [0.174, 0.142], corner: 0.050),
                .init(y: tall - 0.016, half: [0.184, 0.152], corner: 0.055), .init(y: tall, half: [0.184, 0.152], corner: 0.055), .init(y: tall, half: [0.168, 0.136], corner: 0.048),
                .init(y: 0.020, half: [0.150, 0.118], corner: 0.040), .init(y: 0.018, half: [0.002, 0.002], corner: 0.002),
            ], around: 56)
        }
        kit.form(.joined([bin(0.355).placed(at: [0, 0.092, 0]), bin(0.185).placed(at: [0, 0.562, 0])]), accent, rough: 0.45, in: e)
        // 風を通す穴
        var slots: [Sculpt] = []
        for i in 0..<7 {
            let x: Float = (Float(i) - 3) * 0.038
            for y: Float in [0.200, 0.290] { slots.append(.pad([0.012, 0.060, 0.006], corner: 0.0029, edge: 0.0028).placed(at: [x, y, 0.1325 + (y - 0.10) * 0.048], turn: turn(0.047, [1, 0, 0]))) }
            slots.append(.pad([0.012, 0.060, 0.006], corner: 0.0029, edge: 0.0028).placed(at: [x, 0.645, 0.1335], turn: turn(0.047, [1, 0, 0])))
        }
        kit.form(.joined(slots), accent.mixed(Palette.ink, 0.35), in: e)
        kit.form(Self.heap([0.30, 0.17, 0.24], seed: 1.8), Palette.white, at: [0, 0.405, 0], .fabric, in: e)
        kit.form(Self.heap([0.29, 0.14, 0.23], seed: 3.4), Palette.blush, at: [-0.005, 0.735, 0], .fabric, in: e)
        kit.form(Self.heap([0.17, 0.10, 0.16], seed: 0.6), Palette.denim, at: [0.055, 0.790, 0.02], .fabric, in: e)
    }

    // MARK: - 靴の収納

    /// つま先を手前に向けて並べた靴。`places` は左右の足のあいだの床
    private func pairs(_ places: [(at: SIMD3<Float>, color: RGB)], size: Float, in e: Entity) {
        let (upper, sole) = Self.shoe(size, around: 28), around = turn(.pi, [0, 1, 0]), gap: Float = 0.062 * size
        func both(_ part: Sculpt, _ p: SIMD3<Float>) -> [Sculpt] { [-gap, gap].map { part.placed(at: p + [$0, 0, 0], turn: around) } }
        kit.form(.joined(places.flatMap { both(sole, $0.at - [0, 0.012 * size, 0]) }), Palette.white, rough: 0.6, in: e)
        for place in places { kit.form(.joined(both(upper, place.at - [0, 0.012 * size, 0])), place.color, .fabric, in: e) }
    }

    /// 天井近くまである、扉つきの靴箱。真ん中は鍵などを置く台
    func tallShoeCabinet(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, top: Float = 1.62, light = accent.mixed(Palette.white, 0.30)
        var body: [Sculpt] = [
            .block([0.74, 0.07, 0.29], r: 0.005, at: [0, 0.036, -0.015]), .block([0.78, 0.735, 0.32], r: 0.008, at: [0, 0.430, -0.010]), .block([0.80, 0.024, 0.36], r: 0.008, at: [0, 0.808, 0]),
            .block([0.78, 0.485, 0.32], r: 0.008, at: [0, 1.358, -0.010]), .block([0.80, 0.024, 0.36], r: 0.008, at: [0, top - 0.012, 0]), .block([0.76, 0.32, 0.012], r: 0.003, at: [0, 0.965, -0.160]),
        ]
        for x: Float in [-0.379, 0.379] { body.append(.block([0.022, 0.32, 0.32], r: 0.005, at: [x, 0.965, -0.010])) }
        kit.form(.joined(body), accent, .wood, in: e)
        // 横板の並んだ、風の通る扉
        var doors: [Sculpt] = [], slats: [Sculpt] = [], pulls: [Sculpt] = []
        for x: Float in [-0.193, 0.193] {
            for (y, tall) in [(Float(0.430), Float(0.715)), (1.358, 0.465)] {
                for side: Float in [-1, 1] { doors.append(.block([0.040, tall, 0.018], r: 0.005, at: [x + side * 0.168, y, 0.158])) }
                for side: Float in [-1, 1] { doors.append(.block([0.300, 0.040, 0.018], r: 0.005, at: [x, y + side * (tall / 2 - 0.020), 0.158])) }
                let count = Int((tall - 0.09) / 0.032)
                for i in 0..<count {
                    let step: Float = (tall - 0.09) / Float(count)
                    slats.append(.block([0.300, 0.026, 0.007], r: 0.003, at: [x, y - tall / 2 + 0.045 + step * (Float(i) + 0.5), 0.157], turn: turn(0.45, [1, 0, 0])))
                }
            }
            pulls.append(.tube([[x * 0.13, 0.62, 0.172], [x * 0.13, 0.72, 0.172]], 0.007, isSmooth: false))
            pulls.append(.tube([[x * 0.13, 1.19, 0.172], [x * 0.13, 1.29, 0.172]], 0.007, isSmooth: false))
        }
        kit.form(.joined(doors), light, .wood, in: e)
        kit.form(.joined(slats), light.mixed(Palette.white, 0.18), .wood, in: e)
        kit.form(.joined(pulls), Palette.ink, rough: 0.4, in: e)
        // 鍵の皿と、鉢
        kit.form(.lathe([[0, 0], [0.066, 0], [0.080, 0.020], [0.074, 0.021], [0.060, 0.006], [0, 0.006]], round: 0.005, around: 40), Palette.teal, at: [-0.17, 0.820, 0.03], .ceramic, in: e)
        kit.form(.joined([Sculpt.torus(0.017, 0.0028, around: 20).placed(at: [-0.18, 0.832, 0.035]), .block([0.042, 0.004, 0.011], r: 0.002, at: [-0.143, 0.832, 0.035])]), Palette.marigold, .metal, in: e)
        kit.plant(height: 0.21, leaves: 8, pot: Palette.white, seed: "genkan", in: e, at: [0.20, 0.820, 0.0])
        surface(f, w: 0.74, d: 0.30, y: top)
    }

    /// 板を3段渡しただけの、背の低い靴置き
    func shoeRack(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, shelves: [Float] = [0.105, 0.325, 0.545]
        var metal: [Sculpt] = []
        for x: Float in [-0.355, 0.355] {
            metal.append(.tube([[x, 0.010, -0.125], [x, 0.520, -0.125], [x, 0.575, -0.105], [x, 0.575, 0.105], [x, 0.520, 0.125], [x, 0.010, 0.125]], 0.010))
            for y in shelves { metal.append(.tube([[x, y - 0.014, -0.125], [x, y - 0.014, 0.125]], 0.007, isSmooth: false, around: 8)) }
        }
        kit.form(.joined(metal), Palette.ink, rough: 0.4, in: e)
        kit.form(.joined(shelves.map { .block([0.705, 0.016, 0.285], r: 0.006, at: [0, $0, 0]) }), accent, .wood, in: e)
        let y = shelves.map { $0 + 0.008 }
        pairs([
            ([-0.235, y[0], 0], Palette.tomato), ([0, y[0], 0], Palette.ink), ([0.235, y[0], 0], Palette.marigold),
            ([-0.235, y[1], 0], Palette.denim), ([0.02, y[1], 0], Palette.blush), ([-0.18, y[2], 0], Palette.teal),
        ], size: 0.88, in: e)
        kit.plant(height: 0.11, leaves: 7, pot: Palette.white, seed: "shoe rack", in: e, at: [0.25, y[2], 0])
        surface(f, 0.10, 0, w: 0.40, d: 0.24, y: y[2])
    }

    /// 座って履ける靴箱
    func shoeBench(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, seat: Float = 0.405
        var wood: [Sculpt] = [.block([0.90, 0.026, 0.34], r: 0.009, at: [0, seat - 0.013, 0]), .block([0.86, 0.33, 0.010], r: 0.003, at: [0, 0.215, -0.150])]
        for x: Float in [-0.428, 0.428] { wood.append(.block([0.026, seat - 0.02, 0.32], r: 0.007, at: [x, (seat - 0.02) / 2 + 0.002, 0])) }
        for y: Float in [0.062, 0.222] { wood.append(.block([0.84, 0.018, 0.30], r: 0.005, at: [0, y, 0])) }
        kit.form(.joined(wood), Palette.oak, .wood, in: e)
        kit.form(.pad([0.86, 0.070, 0.31], corner: 0.04, edge: 0.028, crown: 0.010, fine: true), accent, at: [0, seat + 0.034, 0], .fabric, in: e)
        pairs([
            ([-0.28, 0.071, 0], Palette.denim), ([0, 0.071, 0], Palette.white.mixed(Palette.stone, 0.5)), ([0.28, 0.071, 0], Palette.tomato),
            ([-0.28, 0.231, 0], Palette.marigold), ([0.02, 0.231, 0], Palette.ink),
        ], size: 0.90, in: e)
        surface(f, w: 0.76, d: 0.24, y: seat + 0.069)
    }

    /// 履き口の広い、つやのある長靴
    func rainBoots(_ f: Furniture, _ accent: RGB) {
        let rings: [(y: Float, half: SIMD2<Float>, shift: Float)] = [
            (0.022, [0.002, 0.002], 0), (0.022, [0.044, 0.126], 0), (0.036, [0.050, 0.132], 0), (0.058, [0.051, 0.127], 0.004), (0.082, [0.049, 0.108], 0.022), (0.104, [0.047, 0.084], 0.044),
            (0.132, [0.046, 0.066], 0.060), (0.180, [0.049, 0.062], 0.063), (0.250, [0.055, 0.067], 0.062), (0.292, [0.057, 0.069], 0.062), (0.292, [0.050, 0.062], 0.062), (0.180, [0.042, 0.055], 0.062), (0.176, [0.002, 0.002], 0.062),
        ]
        let boot = Sculpt.loft(rings.map { .init(y: $0.y, half: $0.half, corner: $0.half.x * 0.98, shift: [0, $0.shift]) }, around: 44)
        let sole = Sculpt.pad([0.110, 0.026, 0.282], corner: 0.052, edge: 0.008).placed(at: [0, 0.013, 0])
        let band = Sculpt.loft([(Float(0.262), Float(0.0575)), (0.262, 0.0595), (0.284, 0.0605), (0.284, 0.0575)].map { .init(y: $0.0, half: [$0.1, $0.1 + 0.012], corner: $0.1 * 0.98, shift: [0, 0.062]) }, around: 44)
        for (i, side) in [Float(-0.080), 0.080].enumerated() {
            let shoe = Entity()
            shoe.position = [side, 0, Float(i) * 0.020 - 0.010]
            shoe.orientation = turn(side * 1.6, [0, 1, 0])
            f.entity.addChild(shoe)
            kit.form(boot, accent, rough: 0.22, in: shoe)
            kit.form(.joined([sole, band]), Palette.white, rough: 0.5, in: shoe)
        }
    }
}
