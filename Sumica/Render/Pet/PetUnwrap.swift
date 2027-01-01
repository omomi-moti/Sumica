import simd

/// 体の面を切り開いて、1枚の絵に並べる。毛並みを点ごとに描き込むため。
/// 向きの近い三角形をひとかたまりにして、その向きから見た形で並べる
nonisolated struct PetUnwrap {
    /// 開いた後の頂点が、元のどの頂点か。切れ目の頂点は2つ以上に分かれる
    private(set) var sources: [Int] = []
    private(set) var triangles: [UInt32] = []
    /// 絵の中の位置。0〜1
    private(set) var coordinates: [SIMD2<Float>] = []

    /// 体の部分と向きごとの、いちばん大きなかたまりの置き場所
    private var windows: [Int: Chart] = [:]
    private var scale: Float = 1

    /// 体の面に重ねる部品（まぶたなど）が、下の毛と同じ絵を使うための位置。`side` は 0 から順に +x -x +y -y +z -z
    func window(_ p: SIMD3<Float>, bone: Int, side: Int) -> SIMD2<Float>? {
        let label = side + 6 * Self.limb(of: bone)
        return windows[label].map { $0.at + (Self.flat(p, label, $0.isTurned) - $0.low) * scale }
    }

    private struct Chart {
        var triangles: [Int]
        var low: SIMD2<Float>, size: SIMD2<Float>
        var isTurned: Bool
        var at = SIMD2<Float>.zero
    }

    init(_ shape: PetShape, pixels: Int) {
        let faces = shape.triangles.count / 3
        func corners(_ face: Int) -> [Int] { (0..<3).map { Int(shape.triangles[face * 3 + $0]) } }
        let normals = (0..<faces).map { face in simd_normalize(corners(face).reduce(SIMD3<Float>.zero) { $0 + shape.normals[$1] }) }
        let limbs = (0..<faces).map { face -> Int in
            let influence = shape.influences[Int(shape.triangles[face * 3])], strongest = (0..<4).max { influence.weights[$0] < influence.weights[$1] } ?? 0
            return Self.limb(of: Int(influence.bones[strongest]))
        }
        let neighbors = Self.neighbors(shape.triangles)

        /// 向き6通り × 体の部分
        var labels = (0..<faces).map { Self.side(normals[$0]) + 6 * limbs[$0] }
        // まわりと違うものを、多いほうに合わせる
        for _ in 0..<4 {
            let before = labels
            for face in 0..<faces {
                let around = neighbors[face].map { before[$0] }
                if let common = around.first(where: { label in around.filter { $0 == label }.count >= 2 }), common != before[face], simd_dot(Self.axis(common % 6), normals[face]) > 0.25 { labels[face] = common }
            }
        }
        var charts = Self.pieces(labels, neighbors)
        // 数枚だけの切れ端は、隣のかたまりへ移す
        for piece in charts where piece.count < 10 {
            let around = piece.flatMap { neighbors[$0] }.map { labels[$0] }.filter { $0 != labels[piece[0]] }
            guard let next = around.first(where: { label in piece.allSatisfy { simd_dot(Self.axis(label % 6), normals[$0]) > 0.15 } }) else { continue }
            for face in piece { labels[face] = next }
        }
        charts = Self.pieces(labels, neighbors)

        var laid = charts.map { faces -> Chart in
            let label = labels[faces[0]], points = faces.flatMap(corners).map { Self.flat(shape.positions[$0], label, false) }
            let low = points.reduce(points[0], simd_min), size = points.reduce(points[0], simd_max) - low
            return size.y > size.x ? Chart(triangles: faces, low: [low.y, low.x], size: [size.y, size.x], isTurned: true) : Chart(triangles: faces, low: low, size: size, isTurned: false)
        }
        laid.sort { $0.size.y > $1.size.y }
        scale = Self.pack(&laid, gap: 7 / Float(pixels))

        for chart in laid {
            let label = labels[chart.triangles[0]]
            if (windows[label]?.triangles.count ?? 0) < chart.triangles.count { windows[label] = chart }
            var renumbered: [Int: UInt32] = [:]
            for face in chart.triangles {
                for vertex in corners(face) {
                    if renumbered[vertex] == nil {
                        renumbered[vertex] = UInt32(sources.count)
                        sources.append(vertex)
                        coordinates.append(chart.at + (Self.flat(shape.positions[vertex], label, chart.isTurned) - chart.low) * scale)
                    }
                    triangles.append(renumbered[vertex] ?? 0)
                }
            }
        }
    }

    /// ひとつの向きから見た位置
    private static func flat(_ p: SIMD3<Float>, _ label: Int, _ isTurned: Bool) -> SIMD2<Float> {
        let q = switch label % 6 / 2 {
        case 0: SIMD2(p.z, p.y)
        case 1: SIMD2(p.z, p.x)
        default: SIMD2(p.x, p.y)
        }
        return isTurned ? SIMD2(q.y, q.x) : q
    }

    // MARK: - かたまりに分ける

    private static func limb(of bone: Int) -> Int {
        typealias Bones = PetPlan.Bones
        return switch bone {
        case Bones.leftEar: 1
        case Bones.rightEar: 2
        case Bones.head: 3
        case Bones.tail..<Bones.legs: 4
        case Bones.legs..<Bones.hubs: 5 + (bone - Bones.legs) / 4
        default: 0
        }
    }

    private static func axis(_ side: Int) -> SIMD3<Float> {
        var axis = SIMD3<Float>.zero
        axis[side / 2] = side % 2 == 0 ? 1 : -1
        return axis
    }

    private static func side(_ normal: SIMD3<Float>) -> Int { (0..<6).max { simd_dot(axis($0), normal) < simd_dot(axis($1), normal) } ?? 0 }

    private static func neighbors(_ triangles: [UInt32]) -> [[Int]] {
        var edges: [UInt64: Int] = [:], neighbors = [[Int]](repeating: [], count: triangles.count / 3)
        edges.reserveCapacity(triangles.count)
        for face in neighbors.indices {
            for k in 0..<3 {
                let a = triangles[face * 3 + k], b = triangles[face * 3 + (k + 1) % 3], key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
                if let other = edges[key] {
                    neighbors[face].append(other)
                    neighbors[other].append(face)
                } else {
                    edges[key] = face
                }
            }
        }
        return neighbors
    }

    /// 同じ印でつながったかたまり
    private static func pieces(_ labels: [Int], _ neighbors: [[Int]]) -> [[Int]] {
        var isTaken = [Bool](repeating: false, count: labels.count), pieces: [[Int]] = []
        for first in labels.indices where !isTaken[first] {
            var piece = [first], next = 0
            isTaken[first] = true
            while next < piece.count {
                for other in neighbors[piece[next]] where !isTaken[other] && labels[other] == labels[first] {
                    isTaken[other] = true
                    piece.append(other)
                }
                next += 1
            }
            pieces.append(piece)
        }
        return pieces
    }

    /// 棚に並べるように、左から順に詰める。入りきるいちばん大きな縮尺を返す
    private static func pack(_ charts: inout [Chart], gap: Float) -> Float {
        let area = charts.reduce(Float(0)) { $0 + $1.size.x * $1.size.y }
        var scale = (1 / max(area, 1e-6)).squareRoot()
        while scale > 0 {
            var at = SIMD2<Float>(repeating: gap), shelf: Float = 0, fits = true
            for i in charts.indices {
                let size = charts[i].size * scale
                if at.x + size.x + gap > 1 { at = [gap, at.y + shelf + gap]; shelf = 0 }
                fits = fits && at.x + size.x + gap <= 1 && at.y + size.y + gap <= 1
                charts[i].at = at
                at.x += size.x + gap
                shelf = max(shelf, size.y)
            }
            if fits { return scale }
            scale *= 0.97
        }
        return scale
    }
}
