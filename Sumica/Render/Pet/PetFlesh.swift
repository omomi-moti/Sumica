import simd

/// 肉のかたまりをなめらかにつないだ面までの、距離の式。内側が負。
/// 骨を曲げた姿でも同じ式で測れるので、面を張るときと、姿勢ごとの肉づきを直すときの両方で使う
nonisolated struct PetFlesh {
    private struct Piece {
        var at: SIMD3<Float>, to = SIMD3<Float>.zero
        var radius: SIMD3<Float>
        /// 骨の回転を戻す
        var back: simd_quatf?
        var isEgg: Bool, isHollow: Bool
        var blend: Float

        func distance(_ p: SIMD3<Float>) -> Float {
            if isEgg {
                let q = back.map { $0.act(p - at) } ?? p - at, near = simd_length(q / radius), slope = simd_length(q / (radius * radius))
                return slope > 1e-6 ? near * (near - 1) / slope : -radius.min()
            }
            let along = to - at, t = min(max(simd_dot(p - at, along) / simd_length_squared(along), 0), 1)
            return simd_distance(p, at + along * t) - (radius.x + (radius.y - radius.x) * t)
        }
    }

    private struct Group {
        var pieces: [Piece]
        var blend: Float
        var center: SIMD3<Float>
        var size: Float
    }

    private let groups: [Group]

    /// `frame` を渡すと、骨を曲げた姿で測る
    init(_ plan: PetPlan, _ frame: PetFrame? = nil) {
        func place(_ p: SIMD3<Float>, _ bone: Int) -> SIMD3<Float> { frame?.place(p, on: bone, of: plan) ?? p }
        groups = plan.parts.map { part in
            let pieces = part.lumps.map { lump in
                switch lump.form {
                case .egg(let radius):
                    Piece(at: place(lump.at, lump.bone), radius: radius, back: frame.map { $0.turns[lump.bone].inverse }, isEgg: true, isHollow: lump.isHollow, blend: lump.blend)
                case .rod(let to, let end, let from, let radius):
                    Piece(at: place(lump.at, lump.bone), to: place(to, end), radius: [from, radius, 0], isEgg: false, isHollow: lump.isHollow, blend: lump.blend)
                }
            }
            let solid = pieces.filter { !$0.isHollow }, ends = solid.flatMap { $0.isEgg ? [$0.at] : [$0.at, $0.to] }
            let center = ends.reduce(.zero, +) / Float(max(ends.count, 1))
            let size = solid.map { piece in (piece.isEgg ? simd_distance(piece.at, center) : max(simd_distance(piece.at, center), simd_distance(piece.to, center))) + piece.radius.max() }.max() ?? 0
            return Group(pieces: pieces, blend: part.blend, center: center, size: size + 0.012)
        }
    }

    static func join(_ a: Float, _ b: Float, _ blend: Float) -> Float {
        let h = max(blend - abs(a - b), 0) / blend
        return min(a, b) - h * h * blend * 0.25
    }

    /// 1つの部分だけの距離
    func distance(_ p: SIMD3<Float>, part: Int) -> Float {
        var d = Float.infinity
        for piece in groups[part].pieces {
            let next = piece.distance(p)
            d = d == .infinity ? next : piece.isHollow ? -Self.join(-d, next, piece.blend) : Self.join(d, next, piece.blend)
        }
        return d
    }

    func distance(_ p: SIMD3<Float>, skipping: (Int) -> Bool = { _ in false }) -> Float {
        var d = Float.infinity
        for (i, group) in groups.enumerated() where !skipping(i) {
            // つなぐ幅より遠ければ、式を解いても値は変わらない
            let far = simd_distance(p, group.center) - group.size
            if far > d + group.blend { continue }
            let next = distance(p, part: i)
            d = d == .infinity ? next : Self.join(d, next, group.blend)
        }
        return d
    }

    /// 面の向き（距離の増える向き）
    func slope(_ p: SIMD3<Float>, step e: Float = 0.0012, skipping: (Int) -> Bool = { _ in false }) -> SIMD3<Float> {
        let a = SIMD3<Float>(1, -1, -1), b = SIMD3<Float>(-1, -1, 1), c = SIMD3<Float>(-1, 1, -1), d = SIMD3<Float>(1, 1, 1)
        let da = distance(p + a * e, skipping: skipping), db = distance(p + b * e, skipping: skipping)
        let dc = distance(p + c * e, skipping: skipping), dd = distance(p + d * e, skipping: skipping)
        let near: SIMD3<Float> = a * da + b * db, far: SIMD3<Float> = c * dc + d * dd
        return (near + far) / (4 * e)
    }
}
