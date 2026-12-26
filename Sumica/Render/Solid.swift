import Foundation
import RealityKit
import simd

/// 家具の部品1つの、実際の形。上から見た高さを正確に出すために使う
struct Solid {
    enum Shape { case box, ball, cylinder, sculpt(Sculpt) }

    private let shape: Shape
    /// 家具の座標から、部品の座標へ
    private let inverse: float4x4
    private let low: SIMD3<Float>, high: SIMD3<Float>
    /// 計算で作った形は式で解けないので、上から見た高さを升目に写しておく
    private var relief: Relief?
    /// 家具の座標で見た外枠
    let bounds: BoundingBox

    init(_ part: Part, in root: Entity) {
        shape = part.shape
        inverse = part.entity.transformMatrix(relativeTo: root).inverse
        let mesh = part.entity.model?.mesh.bounds ?? BoundingBox()
        (low, high) = (mesh.min, mesh.max)
        bounds = part.entity.visualBounds(relativeTo: root)
        if case .sculpt(let sculpt) = shape { relief = Relief(sculpt, part.entity.transformMatrix(relativeTo: root), bounds) }
    }

    /// 鉛筆や金具のような細い物。埃は積もらない
    var isThin: Bool { bounds.extents.x < 0.05 || bounds.extents.z < 0.05 }

    /// 真上から落とした線が、最初に当たる高さ
    func top(_ x: Float, _ z: Float) -> Float? {
        guard x >= bounds.min.x, x <= bounds.max.x, z >= bounds.min.z, z <= bounds.max.z else { return nil }
        if let relief { return relief.top(x, z) }
        let start: Float = 10
        let o4 = inverse * SIMD4(x, start, z, 1), d4 = inverse * SIMD4(0, -1, 0, 0)
        let o = SIMD3(o4.x, o4.y, o4.z), d = SIMD3(d4.x, d4.y, d4.z)
        var enter = -Float.infinity, leave = Float.infinity
        func clip(_ origin: Float, _ direction: Float, _ low: Float, _ high: Float) {
            if abs(direction) < 1e-6 {
                if origin < low || origin > high { leave = -.infinity }
                return
            }
            let a = (low - origin) / direction, b = (high - origin) / direction
            enter = max(enter, min(a, b))
            leave = min(leave, max(a, b))
        }
        /// 円（球）との交わり
        func clip(_ o: SIMD3<Float>, _ d: SIMD3<Float>) {
            let a = simd_dot(d, d), b = simd_dot(o, d), c = simd_dot(o, o) - high.x * high.x
            if a < 1e-9 {
                if c > 0 { leave = -.infinity }
                return
            }
            let root = b * b - a * c
            guard root >= 0 else { return leave = -.infinity }
            enter = max(enter, (-b - root.squareRoot()) / a)
            leave = min(leave, (-b + root.squareRoot()) / a)
        }
        switch shape {
        case .box: for i in 0..<3 { clip(o[i], d[i], low[i], high[i]) }
        case .ball: clip(o, d)
        case .cylinder:
            clip(o.y, d.y, low.y, high.y)
            clip([o.x, 0, o.z], [d.x, 0, d.z])
        case .sculpt: return nil
        }
        return enter.isFinite && enter <= leave ? start - enter : nil
    }
}

/// 真上から見た高さの升目
private struct Relief {
    private let origin: SIMD2<Float>, cell: SIMD2<Float>
    private let columns: Int, rows: Int
    private var heights: [Float]

    init(_ sculpt: Sculpt, _ transform: float4x4, _ bounds: BoundingBox) {
        origin = [bounds.min.x, bounds.min.z]
        let size = SIMD2(bounds.extents.x, bounds.extents.z)
        columns = min(max(Int(size.x / 0.02), 4), 96) + 1
        rows = min(max(Int(size.y / 0.02), 4), 96) + 1
        cell = simd_max(size, [0.001, 0.001]) / SIMD2(Float(columns - 1), Float(rows - 1))
        var heights = [Float](repeating: -.infinity, count: columns * rows)
        sculpt.rasterize(transform, origin: origin, cell: cell, columns: columns, rows: rows) { heights[$0] = max(heights[$0], $1) }
        self.heights = heights
    }

    func top(_ x: Float, _ z: Float) -> Float? {
        let p = (SIMD2(x, z) - origin) / cell
        let column = min(max(Int(p.x.rounded()), 0), columns - 1), row = min(max(Int(p.y.rounded()), 0), rows - 1)
        let height = heights[row * columns + column]
        return height.isFinite ? height : nil
    }
}

extension Furniture {
    /// 埃や小物が乗る高さ。乗る面の上にある実際の形（布団・枕・座面の丸み）に沿わせる
    func surfaceHeight(_ x: Float, _ z: Float) -> Float? {
        guard let highest = surfaces.map(\.y).max() else { return nil }
        let p = local(x, z)
        let base = surfaces.filter { $0.contains(p.x, p.y) }.map(\.y).max()
        // 画面や観葉植物のような、面から高く立つ物には乗せない
        return solids.filter { !$0.isThin }.compactMap { $0.top(p.x, p.y) }.filter { $0 <= (base ?? highest) + 0.35 }.max() ?? base
    }

    /// 掃除道具がぶつかる高さ。葉や傘のように、足元より外へ張り出した部分は数えない
    func obstacleHeight(_ x: Float, _ z: Float) -> Float? {
        guard !kind.isFlat else { return nil }
        let p = local(x, z), half = kind.footprint / 2
        guard abs(p.x) <= half.x, abs(p.y) <= half.y else { return nil }
        // 上に乗れない家具は、椅子の脚の間なども含めて丸ごとよける
        if surfaces.isEmpty { return solids.map(\.bounds.max.y).max() }
        return solids.compactMap { $0.top(p.x, p.y) }.max()
    }
}
