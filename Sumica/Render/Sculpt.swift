import Foundation
import RealityKit
import simd

/// 計算で作る形。箱・球・円柱を重ねても出せない、ふくらみ・くぼみ・たるみのある物に使う。
/// 作り方は4つだけ。`pad`（角と縁を丸めた塊）、`loft`（断面を積む）、`tube`（線に沿わせる）、`cloth`（薄い布）。
/// 埃だけは、球を寄せ集めた `fluff` を使う。
/// 同じ色の細かい部品は `joined` で1つにまとめ、描く回数を減らす。
/// 長さはすべてメートル。`uvs` もメートルなので、木目や織り目の細かさはどの家具でも揃う
struct Sculpt: Hashable {
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var uvs: [SIMD2<Float>] = []
    private(set) var triangles: [UInt32] = []

    func makeMesh() -> MeshResource? {
        var descriptor = MeshDescriptor()
        descriptor.positions = .init(positions)
        descriptor.normals = .init(normals)
        descriptor.textureCoordinates = .init(uvs)
        descriptor.primitives = .triangles(triangles)
        return try? .generate(from: [descriptor])
    }

    // MARK: - 綿ぼこり

    /// 小さな球が寄り集まった塊。何百個も並ぶので、球は粗くする
    static func fluff(balls: Int, size: Float) -> Sculpt {
        joined((0..<balls).map { i in
            let angle = Float(i) * 2.4 + Float(balls)
            let away: Float = i == 0 ? 0 : 0.017 * size
            let radius: Float = (i == 0 ? 0.017 : 0.0125 + 0.002 * sin(Float(i) * 2)) * size
            return ball(radius, around: 6).placed(at: [cos(angle) * away * 1.25, radius, sin(angle) * away])
        })
    }

    /// 粗い球。小さくて数の多い物に使う
    static func ball(_ radius: Float, around: Int = 12) -> Sculpt {
        let steps = max(4, around / 2)
        return lathe((0...steps).map { step in
            let a = Float(step) * .pi / Float(steps)
            return SIMD2(sin(a), -cos(a)) * radius
        }, round: 0, around: around)
    }

    // MARK: - まとめる

    /// 同じ色の部品を1つの形にする。何本あっても1回で描けるので、脚・背板・本のように数の多い物はこれでまとめる
    static func joined(_ pieces: [Sculpt]) -> Sculpt {
        var result = Sculpt()
        for piece in pieces {
            let first = UInt32(result.positions.count)
            result.positions += piece.positions
            result.normals += piece.normals
            result.uvs += piece.uvs
            result.triangles += piece.triangles.map { $0 + first }
        }
        return result
    }

    /// まとめる前に、位置と向きを決める。木目が隣の部品とそろわないよう、模様も場所に合わせてずらす
    func placed(at position: SIMD3<Float>, turn: simd_quatf? = nil) -> Sculpt {
        var result = self
        if let turn {
            result.positions = positions.map(turn.act)
            result.normals = normals.map(turn.act)
        }
        result.positions = result.positions.map { $0 + position }
        let slide = SIMD2(position.x * 0.7 + position.y, position.z + position.y * 0.4)
        result.uvs = uvs.map { $0 + slide }
        return result
    }

    /// まとめる板や棒。`Kit.box` と同じ、角の丸い箱
    static func block(_ size: SIMD3<Float>, r: Float = 0.006, at position: SIMD3<Float>, turn: simd_quatf? = nil) -> Sculpt {
        // 丸みが見えないほど小さいときは、12枚の三角形で済ませる。丸めると600枚ほどになる
        if r <= 0.004 { return slat(size).placed(at: position, turn: turn) }
        let radius = min(r, size.min() / 2 * 0.98)
        return pad(size, corner: radius, edge: radius).placed(at: position, turn: turn)
    }

    /// 角の立った箱。木目は長いほうの辺に沿う
    private static func slat(_ size: SIMD3<Float>) -> Sculpt {
        let half = size / 2, long = size.x >= max(size.y, size.z) ? 0 : size.y >= size.z ? 1 : 2
        var sculpt = Sculpt()
        for axis in 0..<3 {
            let across = axis == long ? (axis + 1) % 3 : long, up = 3 - axis - across
            for side: Float in [-1, 1] {
                var normal = SIMD3<Float>.zero
                normal[axis] = side
                let first = UInt32(sculpt.positions.count)
                for (a, b) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] {
                    var p = normal * half
                    p[across] = a * half[across]
                    p[up] = b * half[up]
                    sculpt.positions.append(p)
                    sculpt.normals.append(normal)
                    sculpt.uvs.append([p[across], p[up]])
                }
                // 外から見て左回りになるように並べる
                let isOutward = ((across + 1) % 3 == up) == (side > 0)
                let corners: [UInt32] = isOutward ? [0, 1, 2, 0, 2, 3] : [0, 2, 1, 0, 3, 2]
                sculpt.triangles += corners.map { $0 + first }
            }
        }
        return sculpt
    }

    // MARK: - 塊

    /// 角と縁を丸めた塊。`corner` は上から見た角、`edge` は縁の丸み、`crown` は上面のふくらみ。
    /// 縁を大きくするとクッション、小さくすると板になる
    static func pad(
        _ size: SIMD3<Float>, corner: Float, edge: Float, crown: Float = 0, fine: Bool = false, bend: (SIMD3<Float>) -> SIMD3<Float> = { $0 }
    ) -> Sculpt {
        let half = SIMD2(size.x, size.z) / 2, narrow = half.min()
        let edge = min(edge, narrow), corner = min(max(corner, edge), narrow)
        let shoulder = size.y / 2 - crown, rise = min(edge, (size.y - crown) / 2)
        let steps = fine ? 7 : 4, inner = crown > 0 || fine ? 6 : 1
        // 底の真ん中から外へ出て、縁を回り、上の真ん中へ戻る
        var profile: [SIMD2<Float>] = []
        for i in 0..<inner { profile.append([narrow + (edge - narrow) * Float(i) / Float(inner), -size.y / 2]) }
        for i in 0...steps {
            let a = Float(i) / Float(steps) * .pi / 2
            profile.append([edge * (1 - sin(a)), -size.y / 2 + rise * (1 - cos(a))])
        }
        for i in 0...steps {
            let a = Float(i) / Float(steps) * .pi / 2
            profile.append([edge * (1 - cos(a)), shoulder - rise * (1 - sin(a))])
        }
        for i in 1...inner {
            let t = Float(i) / Float(inner)
            profile.append([edge + (narrow - edge) * t, shoulder + crown * (1 - (1 - t) * (1 - t))])
        }
        let rings = profile.map { Ring(y: $0.y, half: half - SIMD2(repeating: $0.x), corner: corner - $0.x) }
        return loft(rings, around: corner > 0.2 ? 80 : fine ? 56 : corner > 0.05 ? 32 : 16, isStanding: size.y > max(size.x, size.z), bend: bend)
    }

    // MARK: - 断面を積む

    /// 上から見た、角の丸い長方形の断面。`corner` を `half` と同じにすると円になる
    struct Ring {
        var y: Float
        var half: SIMD2<Float>
        var corner: Float
        var shift: SIMD2<Float> = .zero
    }

    /// 断面を順に積んだ形。底の中心から始めて外を上り、口を越えて内側へ下りると、中がくぼんだ器になる。
    /// `isStanding` は木目を縦に通すときに使う
    static func loft(_ rings: [Ring], around: Int = 40, isStanding: Bool = false, bend: (SIMD3<Float>) -> SIMD3<Float> = { $0 }) -> Sculpt {
        guard let widest = rings.max(by: { $0.half.x + $0.half.y < $1.half.x + $1.half.y }) else { return Sculpt() }
        // いちばん広い断面で、角と辺への点の配り方を決める。全部の断面で同じ配り方にしないと、面がねじれる
        let arc = max(widest.corner, 0.0001) * .pi / 2, spanX = 2 * (widest.half.x - widest.corner), spanZ = 2 * (widest.half.y - widest.corner)
        let density = Float(around) / (4 * arc + 2 * spanX + 2 * spanZ)
        func count(_ span: Float) -> Int { span < 0.002 ? 0 : max(1, Int((span * density).rounded())) }
        let arcSteps = max(3, Int((arc * density).rounded())), alongX = count(spanX), alongZ = count(spanZ)

        func outline(_ ring: Ring) -> [SIMD2<Float>] {
            let half = simd_max(ring.half, .zero), corner = min(max(ring.corner, 0), half.min())
            let center = half - SIMD2(repeating: corner)
            var points: [SIMD2<Float>] = []
            for (quarter, sign) in [SIMD2<Float>(1, 1), [-1, 1], [-1, -1], [1, -1]].enumerated() {
                func onArc(_ quarter: Int, _ sign: SIMD2<Float>, _ t: Float) -> SIMD2<Float> {
                    let a = (Float(quarter) + t) * .pi / 2
                    return sign * center + corner * SIMD2(cos(a), sin(a))
                }
                for i in 0..<arcSteps { points.append(onArc(quarter, sign, Float(i) / Float(arcSteps)) + ring.shift) }
                let steps = quarter.isMultiple(of: 2) ? alongX : alongZ
                let from = onArc(quarter, sign, 1)
                let to = quarter.isMultiple(of: 2) ? SIMD2(-from.x, from.y) : SIMD2(from.x, -from.y)
                for i in 0..<steps { points.append(simd_mix(from, to, SIMD2(repeating: Float(i) / Float(steps))) + ring.shift) }
            }
            return points
        }

        let rows = rings.map { ring in outline(ring).map { bend([$0.x, ring.y, $0.y]) } }
        var sculpt = Sculpt()
        sculpt.addGrid(rows, isLoop: true)
        // 水平な面は真上から、側面は周りに沿って模様を貼る。長いほうを木目の向きにする
        let isDeep = widest.half.y > widest.half.x
        for (i, p) in sculpt.positions.enumerated() {
            if abs(sculpt.normals[i].y) > 0.7 {
                sculpt.uvs[i] = isDeep ? [p.z, p.x] : [p.x, p.z]
            } else if isStanding {
                sculpt.uvs[i] = [sculpt.uvs[i].y, sculpt.uvs[i].x]
            }
        }
        return sculpt
    }

    /// 円い断面を積む。`profile` は（半径, 高さ）の並び
    static func lathe(_ profile: [SIMD2<Float>], round radius: Float = 0.008, around: Int = 40, isStanding: Bool = false, bend: (SIMD3<Float>) -> SIMD3<Float> = { $0 }) -> Sculpt {
        loft(rounded(profile, radius).map { Ring(y: $0.y, half: [$0.x, $0.x], corner: $0.x) }, around: around, isStanding: isStanding, bend: bend)
    }

    /// 寝かせた輪
    static func torus(_ radius: Float, _ thickness: Float, around: Int = 48) -> Sculpt {
        let ring = (0...10).map { i -> SIMD2<Float> in
            let a = Float(i) / 10 * 2 * .pi
            return [radius - cos(a) * thickness, -sin(a) * thickness]
        }
        return lathe(ring, round: 0, around: around)
    }

    /// 折れ線の角を丸める
    static func rounded(_ points: [SIMD2<Float>], _ radius: Float, steps: Int = 4) -> [SIMD2<Float>] {
        guard points.count > 2, let first = points.first, let last = points.last else { return points }
        var result = [first]
        for i in 1..<(points.count - 1) {
            let p = points[i], before = points[i - 1] - p, after = points[i + 1] - p
            let reach = min(radius, simd_length(before) * 0.48, simd_length(after) * 0.48)
            guard reach > 0.0002 else {
                result.append(p)
                continue
            }
            let from = p + simd_normalize(before) * reach, to = p + simd_normalize(after) * reach
            for s in 0...steps {
                let t = Float(s) / Float(steps)
                result.append(from * ((1 - t) * (1 - t)) + p * (2 * t * (1 - t)) + to * (t * t))
            }
        }
        result.append(last)
        return result
    }

    // MARK: - 線に沿わせる

    /// 点をなめらかにつないだ管。端は丸い。`end` を変えると先細りになる
    static func tube(_ points: [SIMD3<Float>], _ radius: Float, end: Float? = nil, isSmooth: Bool = true, around: Int = 12) -> Sculpt {
        let path = isSmooth ? smoothed(points) : points
        guard path.count > 1 else { return Sculpt() }
        let last = path.count - 1
        var normal = SIMD3<Float>(0, 0, 0)
        var rows: [[SIMD3<Float>]] = []
        func ring(_ center: SIMD3<Float>, _ tangent: SIMD3<Float>, _ radius: Float) {
            // 前の断面の向きを引き継ぎ、管がねじれないようにする
            if simd_length(normal) < 0.5 { normal = abs(tangent.y) < 0.9 ? [0, 1, 0] : [1, 0, 0] }
            normal = simd_normalize(normal - tangent * simd_dot(normal, tangent))
            let side = simd_cross(normal, tangent)
            rows.append((0..<around).map { j in
                let a = Float(j) / Float(around) * 2 * .pi
                return center + (normal * cos(a) + side * sin(a)) * radius
            })
        }
        for (i, p) in path.enumerated() {
            let tangent = simd_normalize(path[min(i + 1, last)] - path[max(i - 1, 0)])
            let r = radius + ((end ?? radius) - radius) * Float(i) / Float(last)
            if i == 0 { for s in 0..<3 { cap(-cos(Float(s) / 3 * .pi / 2), sin(Float(s) / 3 * .pi / 2)) } }
            ring(p, tangent, r)
            if i == last { for s in (0..<3).reversed() { cap(cos(Float(s) / 3 * .pi / 2), sin(Float(s) / 3 * .pi / 2)) } }
            func cap(_ along: Float, _ across: Float) { ring(p + tangent * (r * along), tangent, max(r * across, r * 0.02)) }
        }
        var sculpt = Sculpt()
        sculpt.addGrid(rows, isLoop: true)
        sculpt.uvs = sculpt.uvs.map { [$0.y, $0.x] }
        return sculpt
    }

    private static func smoothed(_ points: [SIMD3<Float>], steps: Int = 6) -> [SIMD3<Float>] {
        guard points.count > 2 else { return points }
        var result: [SIMD3<Float>] = []
        for i in 0..<(points.count - 1) {
            let a = points[max(i - 1, 0)], b = points[i], c = points[i + 1], d = points[min(i + 2, points.count - 1)]
            let near: SIMD3<Float> = a * 2 - b * 5, round: SIMD3<Float> = near + c * 4 - d
            let turn: SIMD3<Float> = b * 3 - a - c * 3, twist: SIMD3<Float> = turn + d
            for s in 0..<steps {
                let t = Float(s) / Float(steps)
                let linear: SIMD3<Float> = (c - a) * t
                let square: SIMD3<Float> = round * (t * t), cube: SIMD3<Float> = twist * (t * t * t)
                result.append(b + (linear + square + cube) * 0.5)
            }
        }
        result.append(points[points.count - 1])
        return result
    }

    // MARK: - 薄い布

    /// 厚みのある布。`point` は裏側の面で、u と v は 0〜1。縁は自然に薄くなる。
    /// 面の表は、u の向きと v の向きの外積の側
    static func cloth(_ columns: Int, _ rows: Int, thickness: Float, hem: Float = 0.04, _ point: (Float, Float) -> SIMD3<Float>) -> Sculpt {
        // 縁の丸みを出すため、端だけ細かく刻む
        func stops(_ count: Int) -> [Float] {
            let near: [Float] = [Float(0), 0.12, 0.45].map { $0 * hem }, far: [Float] = near.reversed().map { 1 - $0 }
            let middle: [Float] = (0...count).map { hem + (1 - 2 * hem) * Float($0) / Float(count) }
            return near + middle + far
        }
        func thin(_ t: Float) -> Float {
            let d = 1 - min(min(t, 1 - t) / hem, 1)
            return max(0, 1 - d * d).squareRoot()
        }
        let us = stops(columns), vs = stops(rows)
        let under = vs.map { v in us.map { point($0, v) } }
        let facing = gridNormals(under, isLoop: false)
        let over = vs.indices.map { i in us.indices.map { j in under[i][j] - facing[i][j] * (thickness * thin(us[j]) * thin(vs[i])) } }
        var sculpt = Sculpt()
        sculpt.addGrid(over.map { $0.reversed() }, isLoop: false)
        sculpt.addGrid(under, isLoop: false)
        return sculpt
    }

    // MARK: - 格子から面を張る

    /// 行を順につないで面を張る。表は「行の進む向き」と「列の進む向き」の外積の側
    private mutating func addGrid(_ rows: [[SIMD3<Float>]], isLoop: Bool) {
        let count = rows[0].count, columns = isLoop ? count + 1 : count, start = UInt32(positions.count)
        let facing = Self.gridNormals(rows, isLoop: isLoop)
        // 模様の座標は、いちばん長い行と、真ん中の列に沿って測る
        var around = [Float](repeating: 0, count: columns), along: Float = 0
        for j in 1..<columns { around[j] = around[j - 1] + (rows.map { simd_distance($0[j % count], $0[j - 1]) }.max() ?? 0) }
        for (i, row) in rows.enumerated() {
            if i > 0 { along += simd_distance(row[count / 2], rows[i - 1][count / 2]) }
            for j in 0..<columns {
                positions.append(row[j % count])
                normals.append(facing[i][j % count])
                uvs.append([around[j], along])
            }
        }
        for i in 0..<(rows.count - 1) {
            for j in 0..<(columns - 1) {
                let a = start + UInt32(i * columns + j), b = a + 1, c = a + UInt32(columns), d = c + 1
                triangles += [a, c, b, b, c, d]
            }
        }
    }

    private static func gridNormals(_ rows: [[SIMD3<Float>]], isLoop: Bool) -> [[SIMD3<Float>]] {
        let count = rows[0].count, last = rows.count - 1
        var result = rows.indices.map { i in
            (0..<count).map { j -> SIMD3<Float> in
                let right = isLoop ? (j + 1) % count : min(j + 1, count - 1), left = isLoop ? (j + count - 1) % count : max(j - 1, 0)
                let across = rows[i][right] - rows[i][left], along = rows[min(i + 1, last)][j] - rows[max(i - 1, 0)][j]
                let normal = simd_cross(along, across), length = simd_length(normal)
                return length > 1e-9 ? normal / length : .zero
            }
        }
        // 1点に集まった端では向きが決まらない。隣の行から借りる
        for i in stride(from: last - 1, through: 0, by: -1) { for j in 0..<count where result[i][j] == .zero { result[i][j] = result[i + 1][j] } }
        for i in 1...last { for j in 0..<count where result[i][j] == .zero { result[i][j] = result[i - 1][j] } }
        return result
    }
}

extension Sculpt {
    /// RealityKit が作ったメッシュから読み取る
    init(reading mesh: MeshResource) {
        for model in mesh.contents.models {
            for part in model.parts {
                let start = UInt32(positions.count)
                positions += part.positions.elements
                triangles += (part.triangleIndices?.elements ?? []).map { $0 + start }
            }
        }
    }

    /// 真上から見た格子に、面の高さを書き込む。`visit` は（格子の番号, 高さ）
    func rasterize(_ transform: float4x4, origin: SIMD2<Float>, cell: SIMD2<Float>, columns: Int, rows: Int, visit: (Int, Float) -> Void) {
        let placed = positions.map { p in
            let q = transform * SIMD4(p, 1)
            return SIMD3(q.x, q.y, q.z)
        }
        for t in stride(from: 0, to: triangles.count - 2, by: 3) {
            let a = placed[Int(triangles[t])], b = placed[Int(triangles[t + 1])], c = placed[Int(triangles[t + 2])]
            let area = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
            guard abs(area) > 1e-10 else { continue }
            let low = (simd_min(simd_min(a, b), c)), high = simd_max(simd_max(a, b), c)
            let x0 = max(0, Int(((low.x - origin.x) / cell.x).rounded(.up))), x1 = min(columns - 1, Int(((high.x - origin.x) / cell.x).rounded(.down)))
            let z0 = max(0, Int(((low.z - origin.y) / cell.y).rounded(.up))), z1 = min(rows - 1, Int(((high.z - origin.y) / cell.y).rounded(.down)))
            guard x0 <= x1, z0 <= z1 else { continue }
            for zi in z0...z1 {
                for xi in x0...x1 {
                    let x = origin.x + Float(xi) * cell.x, z = origin.y + Float(zi) * cell.y
                    let v = ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
                    let w = ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
                    guard v >= -0.001, w >= -0.001, v + w <= 1.001 else { continue }
                    visit(zi * columns + xi, a.y + (b.y - a.y) * v + (c.y - a.y) * w)
                }
            }
        }
    }
}
