import simd

/// 猫の柄と毛並み。頂点ごとに「地の色か白か」「縞や斑の濃さ」「毛の長さと向き」を決める。絵にするのは `PetFur`
struct CatCoat {
    let paint: CatFace.Paint
    private let palette: PetCoat.Palette
    /// 地の色から白へ（横）と、縞や斑へ（縦）。どちらも 0.5 が境目
    private let tone: (Spot) -> SIMD2<Float>

    static func of(_ kind: CatKind) -> CatCoat {
        let ink = RGB(0x2A2523), pink = RGB(0xD98C84), snow = RGB(0xF6F0E6)
        switch kind {
        case .grayWhite:
            return CatCoat(paint: .init(iris: RGB(0xB9A45C), rim: ink, nose: pink), palette: .init(base: RGB(0x767C83), pale: RGB(0x8E9398), mark: RGB(0x5F656C), white: snow)) {
                [$0.isWhite(high: 1), 0.12 + 0.20 * $0.mackerel]
            }
        case .white:
            return CatCoat(paint: .init(iris: RGB(0x7FA9C0), rim: RGB(0x7B625A), nose: RGB(0xE39C93)), palette: .init(base: RGB(0xF3ECE1), pale: RGB(0xFAF5EC), mark: RGB(0xE4D9CA), white: snow, ticking: 0.04)) {
                [0.2 * $0.under, 0.25 * (1 - $0.under)]
            }
        case .black:
            return CatCoat(paint: .init(iris: RGB(0xC79C48), rim: RGB(0x161315), nose: RGB(0x2B2627)), palette: .init(base: RGB(0x363132), pale: RGB(0x4A4341), mark: RGB(0x2A2627), white: RGB(0x544C4A), skin: RGB(0x8A6A66), ticking: 0.16)) {
                [0.4 * $0.under, 0.3 * $0.cloud(26, 1)]
            }
        case .orange:
            return CatCoat(paint: .init(iris: RGB(0xB08B50), rim: RGB(0x5A3524), nose: RGB(0xD9867A)), palette: .init(base: RGB(0xDD9F60), pale: RGB(0xEFCB9C), mark: RGB(0xB86A30), white: snow, blur: 0.13)) {
                [max($0.isWhite(high: 0.35), 0.40 * $0.under), $0.mackerel]
            }
        case .brownTabby:
            return CatCoat(paint: .init(iris: RGB(0x7C919C), rim: ink, nose: RGB(0xBE705E)), palette: .init(base: RGB(0xA38C6E), pale: RGB(0xD3BF9F), mark: RGB(0x43372C), white: RGB(0xE9DCC6), blur: 0.13, ticking: 0.22)) {
                [max($0.muzzle, 0.42 * $0.under, 0.44 * $0.ring), $0.mackerel]
            }
        case .silverTabby:
            return CatCoat(paint: .init(iris: RGB(0x8FA68C), rim: ink, nose: RGB(0xB77468)), palette: .init(base: RGB(0xA3A6A7), pale: RGB(0xCFCFCB), mark: RGB(0x3A3B3F), white: RGB(0xF0EEE8), blur: 0.13, ticking: 0.20)) {
                [max($0.muzzle, 0.42 * $0.under, 0.44 * $0.ring), $0.mackerel]
            }
        case .calico:
            return CatCoat(paint: .init(iris: RGB(0xA8945C), rim: ink, nose: pink), palette: .init(base: RGB(0xD8904E), pale: RGB(0xE3A567), mark: RGB(0x38302E), white: snow)) { spot in
                [spot.patches, 0.5 + spot.division * 1.4]
            }
        case .tortoiseshell:
            return CatCoat(paint: .init(iris: RGB(0xB88C4A), rim: ink, nose: RGB(0x453230)), palette: .init(base: RGB(0xA9673A), pale: RGB(0xC99561), mark: RGB(0x322A27), white: RGB(0x6B4A38), blur: 0.20, ticking: 0.24)) {
                [0.42 * $0.cloud(46, 7), 0.62 + 1.5 * ($0.cloud(30, 3) * 0.55 + $0.cloud(72, 5) * 0.45 - 0.5)]
            }
        case .tuxedo:
            return CatCoat(paint: .init(iris: RGB(0xA6AA70), rim: RGB(0x161315), nose: RGB(0xCF8D86)), palette: .init(base: RGB(0x353133), pale: RGB(0x454042), mark: RGB(0x2A2728), white: snow, ticking: 0.14)) {
                [$0.isWhite(high: 0.55), 0.2]
            }
        case .siamese:
            return CatCoat(paint: .init(iris: RGB(0x6E9EC6), rim: RGB(0x2A201C), nose: RGB(0x3B2A26)), palette: .init(base: RGB(0xE8D9C1), pale: RGB(0xF3E9D8), mark: RGB(0x513B31), white: RGB(0x7A5C4B), skin: RGB(0xA87D72), blur: 0.45, ticking: 0.10)) {
                [0.42 * $0.under * (1 - $0.points), $0.points]
            }
        }
    }

    func look(on shape: PetShape) -> PetCoat {
        PetCoat(palette: palette, hairs: shape.positions.indices.map { i in
            let spot = Spot(shape, i), tone = tone(spot)
            return PetCoat.Hair(white: tone.x, mark: tone.y, bare: spot.bare, length: spot.length, flow: spot.flow, isFilled: spot.socket)
        })
    }
}

// MARK: - 体のどこか

/// 柄を決めるための、頂点の居場所
private struct Spot {
    private typealias Bones = PetPlan.Bones

    let p: SIMD3<Float>, n: SIMD3<Float>
    /// 頭の中心から見た位置（本物の大きさに戻したもの）
    let face: SIMD3<Float>
    private(set) var head: Float = 0, ear: Float = 0, tail: Float = 0, limb: Float = 0, toe: Float = 0
    /// 脚の付け根から先へ、尻尾の付け根から先へ。0〜1
    private(set) var down: Float = 0, back: Float = 0
    private var isHind = false

    init(_ shape: PetShape, _ i: Int) {
        p = shape.positions[i]
        n = shape.normals[i]
        face = (p - CatFace.center) / CatFace.scale
        let (bones, weights) = shape.influences[i]
        for k in 0..<4 {
            let bone = Int(bones[k]), w = weights[k]
            switch bone {
            case Bones.head: head += w
            case Bones.leftEar, Bones.rightEar: ear += w
            case Bones.tail..<Bones.legs:
                tail += w
            case Bones.legs..<Bones.hubs:
                let part = (bone - Bones.legs) % 4
                isHind = bone >= Bones.leg(2, 0)
                if part > 0 { limb += w }
                if part == 3 { toe += w }
                down += w * Float(part)
            default: break
            }
        }
        let rest = shape.plan.rest
        back = Ease.clamp((rest[Bones.tail].z - p.z) / (rest[Bones.tail].z - rest[Bones.tail + Bones.tailCount - 1].z) * 0.875)
        // 関節の間もなめらかに数える
        let root = Bones.leg(isHind ? 2 : 0, 0), q = SIMD3(abs(p.x), p.y, p.z)
        var best = Float.infinity, reached: Float = 0
        for part in 0..<3 {
            let a = rest[root + part], along = rest[root + part + 1] - a, t = Ease.clamp(simd_dot(q - a, along) / simd_length_squared(along))
            let d = simd_distance(q, a + along * t)
            if d < best { (best, reached) = (d, (Float(part) + t) / 3) }
        }
        down = reached
    }

    /// 毛の長さ。口元と足先は短く、ほお・胸・腹・尻尾は長い
    var length: Float {
        var length: Float = 0.0050 + 0.0050 * Ease.smooth(0.175, 0.130, p.y)
        func blend(_ other: Float, _ share: Float) { length += (other - length) * share }
        // 首と胸の前
        blend(0.0130, Ease.smooth(0.075, 0.120, p.z) * Ease.smooth(0.120, 0.160, p.y))
        blend(isHind ? 0.0062 - 0.0036 * down : 0.0088 - 0.0066 * Ease.smooth(0, 0.6, down), Ease.smooth(0.05, 0.6, limb))
        blend(0.0095, Ease.smooth(0.1, 0.6, tail))
        let cheek = Ease.smooth(0.030, 0.046, abs(face.x)) * Ease.smooth(0.030, -0.005, face.y) * Ease.smooth(0.040, 0.010, face.z)
        let snout = Ease.smooth(0.020, 0.052, face.z)
        blend((0.0042 + 0.0055 * cheek) * (1 - 0.72 * snout), Ease.smooth(0.2, 0.8, head))
        blend(0.0020, Ease.smooth(0.1, 0.5, ear))
        // 目のまわりは、ごく短い
        return length * (0.2 + 0.8 * Ease.smooth(0.015, 0.027, eyeAway)) * (1 - 0.6 * toe)
    }

    private var eyeAway: Float { simd_distance(SIMD3(abs(face.x), face.y, face.z), [CatFace.eye.x, CatFace.eye.y, 0.046]) }
    /// 目の玉とまぶたが入って、ふさがる所
    var socket: Float { Ease.smooth(1.5 * CatFace.eyeRadius, 1.0 * CatFace.eyeRadius, simd_length(SIMD2(abs(face.x), face.y) - SIMD2(CatFace.eye.x, CatFace.eye.y))) * Ease.smooth(0.010, 0.022, face.z) }

    /// 毛の流れ。鼻先から後ろへ、背中から尻尾へ、脚では下へ
    var flow: SIMD3<Float> {
        var flow = SIMD3<Float>(0, -0.45 - 1.2 * Ease.smooth(0.21, 0.15, p.y), -1)
        func blend(_ other: SIMD3<Float>, _ share: Float) { flow = simd_mix(flow, other, SIMD3(repeating: share)) }
        blend([p.x * 3, -1, -0.15], Ease.smooth(0.085, 0.125, p.z) * Ease.smooth(0.3, 0.8, n.z))
        blend([0, -1, -0.25], Ease.smooth(0.05, 0.6, limb))
        blend([0, 0, -1], Ease.smooth(0.1, 0.6, tail))
        blend(simd_normalize(face - SIMD3(0, -0.006, 0.058)) * 1.2 + [0, 0, -1], Ease.smooth(0.2, 0.7, head))
        blend([p.x > 0 ? 0.35 : -0.35, 1, 0], Ease.smooth(0.1, 0.5, ear))
        return flow
    }

    /// 耳の中と肉球ほど 1。毛がなく、地肌が見える
    var bare: Float {
        // 耳のくぼみからの離れ具合
        let hollow = CatFace.earHollow, q = SIMD3(abs(face.x), face.y, face.z), along = hollow.to - hollow.from
        let t = Ease.clamp(simd_dot(q - hollow.from, along) / simd_length_squared(along))
        let away = simd_distance(q, hollow.from + along * t) - (hollow.wide + (hollow.narrow - hollow.wide) * t)
        let inner = Ease.smooth(0.2, 0.5, ear) * Ease.smooth(0.0032, -0.0004, away)
        return max(inner, Ease.smooth(0.5, 0.8, toe) * Ease.smooth(-0.70, -0.92, n.y))
    }

    /// 腹の側ほど 1
    var under: Float {
        if head + ear > 0.5 { return Ease.smooth(0, -0.03, face.y) * Ease.smooth(-0.01, 0.03, face.z) }
        if tail > 0.5 { return Ease.smooth(0.3, -0.8, n.y) * 0.6 }
        let chest = Ease.smooth(0.085, 0.125, p.z) * Ease.smooth(0.034, 0.008, abs(p.x) + 0.012 * (cloud(60, 3) - 0.5)) * Ease.smooth(0.0, 0.6, n.z)
        let belly = max(chest, Ease.smooth(0.165, 0.125, p.y) * Ease.smooth(0.35, -0.5, n.y))
        return limb > 0.4 ? max(belly, Ease.smooth(0.5, 0.95, down) * 0.8) : belly
    }

    /// 境目までの距離（m）を、色見本の横の値へ。0.5 が境目で、白い側が大きい
    private func edge(_ d: Float) -> Float { d > -0.010 ? 0.5 + 0.2 * min(1, d / 0.010) : max(0.1, 0.3 + (d + 0.010) * 8) }

    /// 口元とあごの、色の薄い所
    var muzzle: Float {
        let out = SIMD2(face.x / 0.022, (face.y + 0.025) / 0.013)
        return edge(min(0.012 * (1 - simd_length(out)), face.z - 0.030) - 0.03 * (1 - Ease.smooth(0.5, 0.9, head)))
    }

    /// 目を囲む、色の薄い毛
    var ring: Float {
        let away = SIMD2(abs(face.x) - CatFace.eye.x + 0.002, (face.y - CatFace.eye.y) * 0.85)
        return Ease.smooth(0.028, 0.017, simd_length(away)) * Ease.smooth(0.020, 0.034, face.z) * Ease.smooth(0.5, 0.9, head)
    }

    /// はちわれの白。`high` が大きいほど、白が上まで来る
    func isWhite(high: Float) -> Float {
        let wave = (cloud(38, 11) - 0.5) * 0.012, front = Ease.smooth(0.055, 0.125, p.z)
        // 胴。胸は高い所まで白い
        var line = 0.128 + 0.020 * high + front * (0.045 + 0.035 * high) - p.y + wave - max(0, n.y) * 0.03
        func blend(_ other: Float, _ share: Float) { line += (max(-0.03, min(0.03, other)) - line) * share }
        line = max(-0.03, min(0.03, line))
        // 脚は足先から白い。前脚は、胸の白とつながる
        let foot = (down - (isHind ? 0.66 : 0.50) + 0.20 * high) * 0.10 + wave * 0.5
        blend(isHind ? foot : max(foot, line), Ease.smooth(0.05, 0.60, limb))
        blend((back - 0.86) * 0.28 * high - 0.004 * (1 - high), Ease.smooth(0.1, 0.5, tail))
        // 顔。額の一点から、口元へ向けて八の字に広がる
        let fall = 0.012 + 0.016 * high - face.y, half = fall < 0 ? fall : fall * (0.31 + 0.12 * high) + max(0, fall - 0.030) * 1.6
        blend(min(half - abs(face.x), 0.4 * (face.z + 0.006 + 0.02 * high)) + wave * 0.3, Ease.smooth(0.3, 0.7, head))
        blend(-0.03, Ease.smooth(0.2, 0.5, ear))
        return edge(line)
    }

    /// さばの縞。背中から腹へ下りる縦の筋、脚と尻尾の輪、額のM字
    var mackerel: Float {
        let wobble = (cloud(24, 2) - 0.5) * 0.020
        func band(_ x: Float, _ every: Float, _ share: Float = 0) -> Float { 0.5 + 0.5 * sin(2 * .pi * x / every) + share }
        // 背骨に沿う太い1本と、そこから腹へ下りる筋
        let spine = Ease.smooth(0.014, 0.006, abs(p.x)) * Ease.smooth(0.4, 0.8, n.y)
        // 胸の前は首飾りのような横の筋になる
        let bib = Ease.smooth(0.070, 0.125, p.z) * Ease.smooth(-0.2, 0.7, n.z)
        let chestPale = bib * Ease.smooth(0.040, 0.012, abs(p.x))
        let ribs = band(p.z + wobble + 0.10 * abs(p.y - 0.20) + bib * 0.75 * (p.y - 0.20), 0.029, -0.12 - 0.22 * bib) * (1 - 0.6 * Ease.smooth(0.150, 0.118, p.y)) * (1 - 0.6 * chestPale) * (0.72 + 0.56 * cloud(34, 13))
        var dark = max(spine, ribs)
        func blend(_ other: Float, _ share: Float) { dark += (other - dark) * share }
        blend(band(down * (isHind ? 0.20 : 0.17) + wobble * 0.4, 0.024, -0.14) * (1 - 0.7 * toe), Ease.smooth(0.10, 0.65, limb))
        blend(max(band(p.z, 0.038, -0.06), Ease.smooth(0.80, 0.90, back)), Ease.smooth(0.1, 0.5, tail))
        // 額の筋は、眉間から頭の後ろへ。目じりからは、ほおへ2本
        let brow = Ease.smooth(0.014, 0.023, face.y) * Ease.smooth(0.034, 0.026, abs(face.x))
        let across: Float = abs(face.x) + 0.007 * (cloud(55, 8) - 0.5) - 0.10 * (face.y - 0.03)
        let lines: Float = 0.30 + 0.30 * cloud(70, 6) + 0.5 * cos(2 * Float.pi * across / 0.0125)
        let cheek = Ease.smooth(0.038, 0.045, abs(face.x)) * Ease.smooth(0.012, 0.002, face.y) * Ease.smooth(0.040, 0.026, face.z)
        let streaks = 0.38 + 0.5 * cos(2 * .pi * (face.y + 0.12 * (0.03 - face.z) + 0.002) / 0.0165)
        blend(max(brow * lines, cheek * streaks, 0.12), Ease.smooth(0.3, 0.7, head))
        blend(0.20 + 0.45 * Ease.smooth(0.045, 0.075, face.y), Ease.smooth(0.2, 0.5, ear))
        return dark
    }

    /// 三毛の、色のある所。大きな斑が、頭・背中・腰・尻尾にある
    var patches: Float {
        let spots: [(SIMD3<Float>, Float)] = [
            (CatFace.center + [0.040, 0.034, 0.010], 0.046), (CatFace.center + [-0.040, 0.034, 0.010], 0.044),
            ([0.045, 0.200, 0.030], 0.058), ([-0.050, 0.195, -0.020], 0.056), ([0.050, 0.180, -0.105], 0.060), ([-0.045, 0.185, -0.130], 0.050), ([-0.045, 0.205, 0.075], 0.036),
        ]
        let wave = (cloud(30, 21) - 0.5) * 0.030
        let near = spots.map { simd_distance(p, $0.0) - $0.1 }.min() ?? 1
        // 額の真ん中と口元は白く残す
        let nose = head > 0.5 ? max(0, 0.013 + 0.35 * max(0, 0.02 - face.y) - abs(face.x)) : 0
        let white = near - wave + nose * 2, colored = max(Ease.smooth(0.1, 0.6, tail), Ease.smooth(0.1, 0.4, ear))
        return edge(white + (-0.02 - white) * colored)
    }

    /// 三毛の斑が、黒か茶か。正なら黒
    var division: Float {
        if tail > 0.4 { return back > 0.45 + 0.2 * (cloud(20, 4) - 0.5) ? 0.35 : -0.35 }
        if head + ear > 0.5 { return max(-0.35, min(0.35, -face.x * 40)) }
        return max(-0.35, min(0.35, sin(p.z * 34 + p.x * 26 + 1.2) * 0.8 + (cloud(28, 9) - 0.5)))
    }

    /// シャムの、色の濃い先端
    var points: Float {
        var dark = 0.05 + 0.10 * Ease.smooth(0.19, 0.24, p.y)
        func blend(_ other: Float, _ share: Float) { dark += (other - dark) * share }
        blend(max(dark, Ease.smooth(0.35, 0.95, down)), Ease.smooth(0, 0.5, limb))
        blend(0.6 + back, Ease.smooth(0, 1, tail))
        blend(0.95 * Ease.smooth(0.052, 0.020, simd_distance(face, [0, -0.006, 0.046])) + 0.08, Ease.smooth(0.2, 0.7, head))
        return dark + (1 - dark) * Ease.smooth(0, 0.8, ear)
    }

    /// なめらかなむら。0〜1。`fine` は 1m あたりの細かさ
    func cloud(_ fine: Float, _ seed: UInt32) -> Float {
        let q = p * fine, cell = q.rounded(.down), t = q - cell, s = t * t * (3 - 2 * t)
        func value(_ x: Float, _ y: Float, _ z: Float) -> Float {
            var h = UInt32(bitPattern: Int32(cell.x + x)) &* 374_761_393 &+ UInt32(bitPattern: Int32(cell.y + y)) &* 668_265_263
            h = h &+ UInt32(bitPattern: Int32(cell.z + z)) &* 2_147_483_647 &+ seed &* 2_246_822_519
            h = (h ^ (h >> 13)) &* 1_274_126_177
            return Float((h ^ (h >> 16)) & 0xffff) / 65535
        }
        func row(_ y: Float, _ z: Float) -> Float { value(0, y, z) * (1 - s.x) + value(1, y, z) * s.x }
        let low = row(0, 0) * (1 - s.y) + row(1, 0) * s.y, high = row(0, 1) * (1 - s.y) + row(1, 1) * s.y
        return low * (1 - s.z) + high * s.z
    }
}
