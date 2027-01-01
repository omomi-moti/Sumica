import simd

/// 決まった姿勢を順につなぐ、ひと続きの動き。
/// 体は姿勢の間をなめらかに通り、足は床を滑らず、1本ずつ持ち上げて踏み替える
nonisolated struct PetClip {
    struct Key {
        /// 手前の姿勢からの秒数
        var after: Float
        var pose: PetPose
        /// 足が宙にある間。踏み替えをせず、姿勢のとおりに動かす
        var isAirborne = false
        /// 踏み替える足の順番
        var order = [2, 3, 0, 1]
    }

    /// 体ごと跳んで移る
    struct Flight {
        var from: SIMD3<Float>, to: SIMD3<Float>
        var start: Float, end: Float
        /// 高いほうの足場から、さらに上がる高さ
        var rise: Float

        func place(at time: Float) -> SIMD3<Float> {
            let t = min(max((time - start) / (end - start), 0), 1), top = max(from.y, to.y) + rise
            var p = from + (to - from) * t
            // 出発点・頂点・着地点を通る放物線
            let up = (top - from.y).squareRoot(), down = (top - to.y).squareRoot(), peak = up / (up + down)
            let away = (t - peak) / (t < peak ? peak : 1 - peak)
            p.y = top - (top - (t < peak ? from.y : to.y)) * away * away
            return p
        }
    }

    private struct Step { let start: Float, end: Float }

    let flight: Flight?
    var length: Float { times[times.count - 1] }
    private var times: [Float] = [0]
    private var poses: [PetPose]
    private var values: [[Float]]
    private var slopes: [[Float]] = []
    /// 姿勢の間ごとの、足の踏み替え
    private var steps: [[Step?]] = []
    private var isAirborne: [Bool] = []

    init(from first: PetPose, _ keys: [Key], flight: Flight? = nil) {
        self.flight = flight
        poses = [first]
        for key in keys {
            let start = times[times.count - 1]
            times.append(start + key.after)
            isAirborne.append(key.isAirborne)
            steps.append(key.isAirborne ? [nil, nil, nil, nil] : Self.steps(from: poses[poses.count - 1], to: key.pose, order: key.order, start: start, length: key.after))
            poses.append(key.pose)
        }
        values = poses.map(\.values)
        slopes = values.indices.map { k in
            guard k > 0, k < values.count - 1 else { return [Float](repeating: 0, count: values[k].count) }
            let before = times[k] - times[k - 1], after = times[k + 1] - times[k]
            return values[k].indices.map { i in
                let a = (values[k][i] - values[k - 1][i]) / before, b = (values[k + 1][i] - values[k][i]) / after
                // 折り返す所では止まり、通り過ぎる所では行き過ぎない速さにする
                guard a * b > 0 else { return 0 }
                let mean = (a * after + b * before) / (before + after)
                return mean.sign == .minus ? max(mean, 2.5 * max(a, b)) : min(mean, 2.5 * min(a, b))
            }
        }
    }

    private static func steps(from: PetPose, to: PetPose, order: [Int], start: Float, length: Float) -> [Step?] {
        let moving = order.filter { simd_distance(from.feet[$0].at, to.feet[$0].at) > 0.004 || abs(from.feet[$0].turn - to.feet[$0].turn) > 0.15 }
        var steps = [Step?](repeating: nil, count: 4)
        // 次の足は、手前の足が下りきる少し前に上がる
        let each = length * 0.92 / (1 + 0.72 * Float(max(moving.count - 1, 0)))
        for (i, foot) in moving.enumerated() {
            let begin = start + length * 0.04 + each * 0.72 * Float(i)
            steps[foot] = Step(start: begin, end: begin + each)
        }
        return steps
    }

    func pose(at time: Float) -> PetPose {
        let time = min(max(time, 0), length)
        let k = min(max((times.firstIndex { $0 > time } ?? times.count) - 1, 0), times.count - 2)
        let span = times[k + 1] - times[k], t = span > 0 ? (time - times[k]) / span : 1
        let t2 = t * t, t3 = t2 * t
        let a = 2 * t3 - 3 * t2 + 1, b = (t3 - 2 * t2 + t) * span, c = 3 * t2 - 2 * t3, d = (t3 - t2) * span
        var pose = poses[k]
        pose.values = values[k].indices.map { a * values[k][$0] + b * slopes[k][$0] + c * values[k + 1][$0] + d * slopes[k + 1][$0] }
        guard !isAirborne[k] else { return pose }
        for i in 0..<4 {
            let from = poses[k].feet[i], to = poses[k + 1].feet[i]
            guard let step = steps[k][i] else {
                (pose.feet[i].at, pose.feet[i].turn) = (to.at, to.turn)
                continue
            }
            let s = min(max((time - step.start) / (step.end - step.start), 0), 1), move = s * s * (3 - 2 * s), arc = sin(.pi * s)
            // 腰が低いときは足も低く運ぶ。高く上げると、ひざが背中から出る
            let lift = min(0.012 + 0.16 * simd_distance(from.at, to.at), 0.034, 0.18 * pose.hip.y)
            pose.feet[i].at = from.at + (to.at - from.at) * move + [0, arc * lift, 0]
            pose.feet[i].turn = from.turn + (to.turn - from.turn) * move
            // 上げた足の側から、重心を逃がす
            pose.hip.x -= (i % 2 == 0 ? 1 : -1) * 0.007 * arc
        }
        return pose
    }
}
