import simd

/// `PetPlan` から張った、ひと続きの体の面。球や筒を重ねるのと違って、首や脚の付け根に継ぎ目が出ない。
/// 頂点ごとに、どの骨にどれだけついて動くかも持つ
nonisolated struct PetShape {
    typealias Bones = PetPlan.Bones

    let plan: PetPlan
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var triangles: [UInt32] = []
    /// 頂点ごとに4本まで
    private(set) var influences: [(bones: SIMD4<Int32>, weights: SIMD4<Float>)] = []
    /// 頂点ごとの、肉づきの直しを受ける割合
    private(set) var refits: [Float] = []

    init(_ plan: PetPlan) {
        self.plan = plan
        let flesh = PetFlesh(plan)
        weave(flesh)
        settle(flesh)
        for p in positions {
            let weights = weights(at: p, flesh)
            let top = weights.indices.sorted { weights[$0] > weights[$1] }.prefix(4)
            var bones = SIMD4<Int32>.zero, shares = SIMD4<Float>.zero
            for (i, bone) in top.enumerated() { (bones[i], shares[i]) = (Int32(bone), weights[bone]) }
            influences.append((bones, shares / shares.sum()))
        }
        let refit = refitOfBones()
        refits = influences.map { bones, weights in (0..<4).reduce(Float(0)) { $0 + refit[Int(bones[$1])] * weights[$1] } }
    }

    private func refitOfBones() -> [Float] {
        var refit = [Float](repeating: 0, count: Bones.count)
        for part in plan.parts {
            for (bone, share) in zip(part.bones, part.refit) { refit[bone] = share }
            if let hub = part.hub { refit[hub] = 1 }
        }
        return refit
    }

    // MARK: - 面を張る

    /// 目盛り。左右対称になるよう、x は 0 から外へ刻む
    private func stops(from: Float, to: Float, fine: [ClosedRange<Float>]) -> [Float] {
        var stops = [from]
        while let last = stops.last, last < to { stops.append(last + (fine.contains { $0.contains(last) } ? plan.fineCell : plan.cell)) }
        return stops
    }

    /// 体がすっぽり入る箱
    private var bounds: (low: SIMD3<Float>, high: SIMD3<Float>) {
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for lump in plan.parts.flatMap(\.lumps) where !lump.isHollow {
            let ends: [(SIMD3<Float>, SIMD3<Float>)] = switch lump.form {
            case .egg(let radius): [(lump.at, radius)]
            case .rod(let to, _, let from, let end): [(lump.at, SIMD3(repeating: from)), (to, SIMD3(repeating: end))]
            }
            for (at, radius) in ends { (low, high) = (simd_min(low, at - radius), simd_max(high, at + radius)) }
        }
        return (low - 0.012, high + 0.012)
    }

    /// 格子の箱のうち、面が横切るものに頂点を1つずつ置き、隣どうしをつなぐ
    private mutating func weave(_ flesh: PetFlesh) {
        let (low, high) = bounds
        let right = stops(from: 0, to: high.x, fine: plan.fine.x), xs = right.dropFirst().reversed().map { -$0 } + right
        let ys = stops(from: low.y, to: high.y, fine: plan.fine.y), zs = stops(from: low.z, to: high.z, fine: plan.fine.z)
        let nx = xs.count, ny = ys.count, nz = zs.count, middle = right.count - 1
        func at(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * ny + y) * nx + x }

        // 面から遠い所は計算しない。まず粗く見て、近いかたまりだけを細かく見る
        var field = [Float](repeating: 1, count: nx * ny * nz)
        let block = 4
        for bz in stride(from: 0, to: nz, by: block) {
            for by in stride(from: 0, to: ny, by: block) {
                for bx in stride(from: middle, to: nx, by: block) {
                    let near = SIMD3(xs[bx], ys[by], zs[bz]), end = SIMD3(xs[min(bx + block, nx - 1)], ys[min(by + block, ny - 1)], zs[min(bz + block, nz - 1)])
                    let far = flesh.distance((near + end) / 2), isNear = abs(far) < simd_distance(near, end) * 0.75 + 0.012
                    for z in bz..<min(bz + block, nz) {
                        for y in by..<min(by + block, ny) {
                            for x in bx..<min(bx + block, nx) {
                                let value = isNear ? flesh.distance([xs[x], ys[y], zs[z]]) : far
                                field[at(x, y, z)] = value
                                field[at(2 * middle - x, y, z)] = value
                            }
                        }
                    }
                }
            }
        }

        var vertex = [Int32](repeating: -1, count: nx * ny * nz)
        for z in 0..<(nz - 1) {
            for y in 0..<(ny - 1) {
                for x in 0..<(nx - 1) {
                    func corner(_ c: Int) -> (value: Float, point: SIMD3<Float>) {
                        let i = x + c & 1, j = y + (c >> 1) & 1, k = z + c >> 2
                        return (field[at(i, j, k)], [xs[i], ys[j], zs[k]])
                    }
                    var inside = 0
                    for c in 0..<8 where field[at(x + c & 1, y + (c >> 1) & 1, z + c >> 2)] < 0 { inside += 1 }
                    guard inside > 0, inside < 8 else { continue }
                    var sum = SIMD3<Float>.zero, crossings: Float = 0
                    for c in 0..<8 {
                        for axis in 0..<3 where c & (1 << axis) == 0 {
                            let a = corner(c), b = corner(c | (1 << axis))
                            guard (a.value < 0) != (b.value < 0) else { continue }
                            sum += simd_mix(a.point, b.point, SIMD3(repeating: a.value / (a.value - b.value)))
                            crossings += 1
                        }
                    }
                    vertex[at(x, y, z)] = Int32(positions.count)
                    positions.append(sum / crossings)
                }
            }
        }

        // 格子の辺を面が横切っていれば、その辺を囲む4つの頂点で四角を張る
        for z in 1..<(nz - 1) {
            for y in 1..<(ny - 1) {
                for x in 1..<(nx - 1) {
                    let here = field[at(x, y, z)] < 0
                    if here != (field[at(x + 1, y, z)] < 0) { quad([at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z)], vertex, flips: !here) }
                    if here != (field[at(x, y + 1, z)] < 0) { quad([at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1)], vertex, flips: !here) }
                    if here != (field[at(x, y, z + 1)] < 0) { quad([at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z)], vertex, flips: !here) }
                }
            }
        }
    }

    private mutating func quad(_ cells: [Int], _ vertex: [Int32], flips: Bool) {
        let q = cells.map { vertex[$0] }
        guard q.allSatisfy({ $0 >= 0 }) else { return }
        let i = (flips ? [q[0], q[3], q[2], q[1]] : q).map { UInt32($0) }
        // 短いほうの対角線で割ると、細い所がぎざぎざしない
        if simd_distance(positions[Int(i[0])], positions[Int(i[2])]) < simd_distance(positions[Int(i[1])], positions[Int(i[3])]) {
            triangles += [i[0], i[1], i[2], i[0], i[2], i[3]]
        } else {
            triangles += [i[1], i[2], i[3], i[1], i[3], i[0]]
        }
    }

    /// 頂点を本当の面の上へ寄せ、面の向きを式の傾きから求める
    private mutating func settle(_ flesh: PetFlesh) {
        for i in positions.indices {
            let g = flesh.slope(positions[i]), move = g * (flesh.distance(positions[i]) / max(simd_length_squared(g), 0.25)), length = simd_length(move)
            positions[i] -= length > 0.003 ? move * (0.003 / length) : move
            normals.append(simd_normalize(g))
        }
    }

    /// くぼんだ所の陰。面から外へ少しずつ離れ、思ったほど遠ざからなければ、まわりにふさがれている
    func shade() -> [Float] {
        let flesh = PetFlesh(plan)
        return positions.indices.map { i in
            var closed: Float = 0
            for (away, share) in [(Float(0.006), Float(26)), (0.014, 14), (0.030, 7), (0.055, 3)] {
                closed += max(0, away - flesh.distance(positions[i] + normals[i] * away)) * share
            }
            return exp(-closed * 1.5)
        }
    }

    // MARK: - 骨につける

    private static func ramp(_ low: Float, _ high: Float, _ x: Float) -> Float {
        let t = min(max((x - low) / (high - low), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// つながった骨のうち、どれについて動くか。関節の前後でなめらかに移る
    private func along(_ bones: [Int], _ soft: [Float], _ p: SIMD3<Float>) -> [Float] {
        let joints = bones.map { plan.rest[$0] }
        var passed: [Float] = [1]
        for i in 1..<max(joints.count, 1) {
            var bend = simd_normalize(joints[i] - joints[i - 1])
            if i + 1 < joints.count { bend = simd_normalize(bend + simd_normalize(joints[i + 1] - joints[i])) }
            passed.append(min(passed[i - 1], Self.ramp(-soft[i - 1], soft[i - 1], simd_dot(p - joints[i], bend))))
        }
        passed.append(0)
        return zip(passed, passed.dropFirst()).map { (here: Float, next: Float) -> Float in here - next }
    }

    private func weights(at p: SIMD3<Float>, _ flesh: PetFlesh) -> [Float] {
        var weights = [Float](repeating: 0, count: Bones.count)
        /// まだどの骨にも渡していない割合
        var free: Float = 1
        let body = plan.parts.indices.filter { $0 == 0 || plan.parts[$0].bones.isEmpty }.map { flesh.distance(p, part: $0) }.min() ?? 0
        let branches = plan.parts.indices.dropFirst().filter { !plan.parts[$0].bones.isEmpty }, away = branches.map { flesh.distance(p, part: $0) }
        for (k, i) in branches.enumerated() {
            let part = plan.parts[i], own = away[k], other = away.indices.filter { $0 != k }.map { away[$0] }.min() ?? 1
            // 体と脚のどちらに近いかで分け合う。隣の脚のほうが近い所と、どこからも遠い所は関係がない
            let share = free * Self.ramp(part.border.x, part.border.y, body - own) * Self.ramp(-0.006, 0.006, other - own) * Self.ramp(0.055, 0.030, own)
            guard share > 0 else { continue }
            let deep = part.hub == nil ? share : max(0, share * 2 - 1)
            for (bone, weight) in zip(part.bones, along(part.bones, part.soft, p)) { weights[bone] += weight * deep }
            if let hub = part.hub { weights[hub] += 1 - abs(share * 2 - 1) }
            free = max(0, free - (part.hub == nil ? share : share * 2))
        }
        let trunk = plan.parts[0]
        for (bone, weight) in zip(trunk.bones, along(trunk.bones, trunk.soft, p)) { weights[bone] += weight * free }
        return weights
    }
}
