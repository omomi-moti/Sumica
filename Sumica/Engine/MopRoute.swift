enum MopRoute {
    /// 長辺に沿って往復する点列。区画内の正規化座標で、点の間隔は実寸でほぼ均等
    static func points(width: Float, depth: Float, brushRadius: Float) -> [SIMD2<Float>] {
        let alongWidth = width >= depth
        let long = alongWidth ? width : depth
        let short = alongWidth ? depth : width
        // 横は拭ける幅の半分だけ内側を通り、前後は端のすぐ手前まで進む
        let inset = min(brushRadius * 0.82, short / 2), reach = min(brushRadius * 0.45, long / 2)
        // 拭いた跡が少しずつ重なる間隔で往復する
        let passes = max(2, Int(((short - inset * 2) / (brushRadius * 1.55)).rounded(.up)) + 1)

        var corners: [SIMD2<Float>] = []
        for pass in 0..<passes {
            let across = inset + (short - inset * 2) * Float(pass) / Float(passes - 1)
            let ends = [reach, long - reach]
            for end in pass.isMultiple(of: 2) ? ends : ends.reversed() {
                corners.append(SIMD2(end, across))
            }
        }
        return resampled(rounded(corners, radius: 0.12), step: 0.04).map { p in
            alongWidth ? SIMD2(p.x / width, p.y / depth) : SIMD2(p.y / width, p.x / depth)
        }
    }

    /// 折り返しの角を丸める。丸みは一定にして、長い区画でも端まで届くようにする
    private static func rounded(_ corners: [SIMD2<Float>], radius: Float) -> [SIMD2<Float>] {
        var result = [corners[0]]
        for i in corners.indices.dropFirst().dropLast() {
            func toward(_ other: SIMD2<Float>) -> SIMD2<Float> {
                let delta = other - corners[i], length = (delta * delta).sum().squareRoot()
                return length > 0 ? corners[i] + delta * (min(radius, length / 2) / length) : corners[i]
            }
            let a = toward(corners[i - 1]), b = toward(corners[i + 1])
            for t in stride(from: Float(0), through: 1, by: 0.25) {
                result.append(a * (1 - t) * (1 - t) + corners[i] * 2 * t * (1 - t) + b * t * t)
            }
        }
        result.append(corners[corners.count - 1])
        return result
    }

    /// 等間隔に取り直す
    static func resampled(_ corners: [SIMD2<Float>], step: Float) -> [SIMD2<Float>] {
        var result = [corners[0]]
        var carry: Float = 0
        for (a, b) in zip(corners, corners.dropFirst()) {
            let delta = b - a
            let length = (delta * delta).sum().squareRoot()
            guard length > 0 else { continue }
            var distance = step - carry
            while distance <= length {
                result.append(a + delta * (distance / length))
                distance += step
            }
            carry = length - (distance - step)
        }
        return result
    }
}
