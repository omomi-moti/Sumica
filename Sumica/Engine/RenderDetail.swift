import Foundation

/// 端末が熱くなったときだけ、3D を描く細かさを下げる。
/// 掃除中は数分描き続けるので、熱で動きがかくつく前に、描く画素を減らして冷ます
struct RenderDetail: Equatable {
    private(set) var isReduced = false

    /// 下げるのは熱くなったとき、戻すのは冷めきったとき。
    /// 間の `fair` で変えると、下げて冷める・戻して熱くなるを繰り返し、見た目が何度も切り替わる
    mutating func update(for heat: ProcessInfo.ThermalState) {
        switch heat {
        case .serious, .critical: isReduced = true
        case .nominal: isReduced = false
        case .fair: break
        @unknown default: break
        }
    }

    /// 1pt を何画素で描くか。`native` は画面の本来の値（iPhone の多くは 3、iPad は 2）
    func scale(native: Double) -> Double {
        guard isReduced else { return native }
        return min(native, max(native * Tuning.hotRenderRatio, Tuning.minimumRenderScale))
    }
}
