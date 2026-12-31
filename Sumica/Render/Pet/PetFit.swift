import simd

/// 姿勢ごとの肉づき。骨で曲げるだけでは、座ったときの太ももが薄くつぶれる。
/// 曲げた骨のまわりで距離の式を立て直し、面をそこへ寄せた分を、姿勢ごとの直しとして持つ
nonisolated extension PetShape {
    /// 頂点と面の向きを、曲げる前にどれだけずらしておけばよいか
    func fit(_ pose: PetPose) -> [(move: SIMD3<Float>, tilt: SIMD3<Float>)] {
        let frame = PetFrame(pose, plan), flesh = PetFlesh(plan, frame), turns = frame.turns.map { simd_float3x3($0) }
        // 頭・尻尾などは、曲げるだけで足りる
        func isAside(_ part: Int) -> Bool { part > 0 && plan.parts[part].hub == nil }
        var bends = [simd_float3x3](repeating: simd_float3x3(), count: positions.count), placed = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for i in positions.indices {
            let (bones, weights) = influences[i]
            for k in 0..<4 where weights[k] > 0 {
                let bone = Int(bones[k])
                bends[i] += weights[k] * turns[bone]
                placed[i] += weights[k] * (turns[bone] * (positions[i] - plan.rest[bone]) + frame.positions[bone])
            }
        }
        let shares = refits, touched = positions.indices.filter { shares[$0] > 0.01 }
        var neighbors = [[Int32]](repeating: [], count: positions.count)
        for t in stride(from: 0, to: triangles.count, by: 3) {
            for k in 0..<3 { neighbors[Int(triangles[t + k])].append(Int32(triangles[t + (k + 1) % 3])) }
        }
        /// 隣の頂点とならす
        func even(_ values: [SIMD3<Float>], _ strength: Float) -> [SIMD3<Float>] {
            var result = values
            for i in touched {
                var sum = SIMD3<Float>.zero
                for n in neighbors[i] { sum += values[Int(n)] }
                result[i] = simd_mix(values[i], sum / Float(neighbors[i].count), SIMD3(repeating: strength * shares[i]))
            }
            return result
        }
        /// 頂点ごとの面の向き
        func facing(_ placed: [SIMD3<Float>]) -> [SIMD3<Float>] {
            var facing = [SIMD3<Float>](repeating: .zero, count: placed.count)
            for t in stride(from: 0, to: triangles.count, by: 3) {
                let (a, b, c) = (Int(triangles[t]), Int(triangles[t + 1]), Int(triangles[t + 2]))
                let wide = simd_cross(placed[b] - placed[a], placed[c] - placed[a])
                for i in [a, b, c] { facing[i] += wide }
            }
            return facing.map { simd_length($0) > 0 ? simd_normalize($0) : $0 }
        }

        // 面へ寄せるのと、頂点の間をならすのを繰り返す
        let start = placed
        for round in 0..<6 {
            let outward = facing(placed)
            for i in touched {
                let d = flesh.distance(placed[i], skipping: isAside)
                // 体の奥にたたまれた所は見えない。無理に外へ出さない
                guard d > -0.030 else { continue }
                let g = flesh.slope(placed[i], step: 0.002, skipping: isAside), steep = max(simd_length_squared(g), 0.3)
                // 曲げて裏返った面は、外の面に重ならないよう体の中へ沈める
                let front = min(max((simd_dot(outward[i], simd_normalize(g)) + 0.1) / 0.5, 0), 1)
                let move = g * ((d + 0.012 * (1 - front)) / steep), length = simd_length(move)
                placed[i] -= (length > 0.012 ? move * (0.012 / length) : move) * shares[i]
            }
            if round < 5 { placed = even(placed, 0.55) }
        }
        var moved = zip(placed, start).map { $0 - $1 }
        for _ in 0..<3 { moved = even(moved, 0.5) }
        placed = zip(start, moved).map { $0 + $1 }

        let outward = even(facing(placed), 0.5)
        return positions.indices.map { i in
            guard shares[i] > 0.01, abs(bends[i].determinant) > 0.02 else { return (.zero, .zero) }
            let back = bends[i].inverse, offset = back * moved[i], length = simd_length(offset)
            let normal = back * outward[i], tilt = (simd_length(normal) > 0 ? simd_normalize(normal) : normals[i]) - normals[i]
            return (length > 0.05 ? offset * (0.05 / length) : offset, tilt * min(1, shares[i] * 1.5))
        }
    }
}
