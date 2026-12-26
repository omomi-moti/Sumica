struct DustGrain {
    /// 区画内の正規化座標（0〜1）
    let position: SIMD2<Float>
    let size: Float
    /// 汚れ度がこの値を超えると現れる
    let threshold: Float
    let turn: Float
    let variant: Int
}

enum DustScatter {
    static func grains(for kind: AreaKind, count: Int) -> [DustGrain] {
        var random = SeededRandom("dust-" + kind.rawValue)
        return (0..<count).map { index in
            DustGrain(
                position: SIMD2(random.range(0.03...0.97), random.range(0.05...0.95)),
                size: random.range(0.55...1.35),
                threshold: 0.10 + 0.72 * Float(index) / Float(count),
                turn: random.range(0...(2 * .pi)),
                variant: Int(random.next() % 3)
            )
        }
    }
}
