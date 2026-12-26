import CoreGraphics
import RealityKit
import UIKit
import simd

/// 物が床に触れるあたりの暗がり。太陽の影だけでは、家具が床から浮いて見える。
/// 家具の実際の形を下から見て、床に近い所ほど濃くにじませる
enum ContactShadow {
    /// 床からの高さ。敷物より上、埃の膜より下
    static let height: Float = 0.026
    private static let cell: Float = 0.02
    private static let margin: Float = 0.26
    private static let color = SIMD3<Float>(0.24, 0.17, 0.16)

    static func entity(_ model: ModelComponent) -> ModelEntity {
        let entity = ModelEntity()
        entity.model = model
        entity.position.y = height
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        return entity
    }

    static func model(under piece: Furniture) -> ModelComponent? {
        let half = piece.kind.footprint / 2 + margin
        let columns = Int(half.x * 2 / cell) + 1, rows = Int(half.y * 2 / cell) + 1
        var lowest = [Float](repeating: .infinity, count: columns * rows)
        for part in piece.parts {
            guard let mesh = part.entity.model?.mesh else { continue }
            let sculpt = if case .sculpt(let sculpt) = part.shape { sculpt } else { Sculpt(reading: mesh) }
            sculpt.rasterize(
                part.entity.transformMatrix(relativeTo: piece.entity), origin: -half, cell: SIMD2(repeating: cell), columns: columns, rows: rows
            ) { lowest[$0] = min(lowest[$0], max($1, 0)) }
        }
        // 触れている所は細く濃く、浮いている所は広く淡く
        let near = blurred(lowest.map { exp(-$0 / 0.05) }, columns, rows, radius: 2)
        let far = blurred(lowest.map { exp(-$0 / 0.30) }, columns, rows, radius: 5)
        return model(columns: columns, rows: rows, size: SIMD2(Float(columns), Float(rows)) * cell) { i in
            // いちばん外は必ず透明にして、板の端を見せない
            let x = i % columns, y = i / columns, rim = min(x, y, columns - 1 - x, rows - 1 - y)
            return (1 - (1 - 0.42 * near[i]) * (1 - 0.40 * far[i])) * min(1, Float(rim) / 3)
        }
    }

    /// 壁や間仕切りの足元。`size` の外側へ `reach` だけにじむ
    static func model(around size: SIMD2<Float>, reach: Float, strength: Float) -> ModelComponent? {
        let full = size + SIMD2(repeating: reach * 2), columns = max(8, Int(full.x / 0.03)), rows = max(8, Int(full.y / 0.03))
        return model(columns: columns, rows: rows, size: full) { i in
            let cell = SIMD2<Float>(Float(i % columns), Float(i / columns)) + 0.5, count = SIMD2<Float>(Float(columns), Float(rows))
            let p: SIMD2<Float> = cell / count * full - full / 2
            let d = simd_length(simd_max(simd_abs(p) - size / 2, .zero)) / reach
            return strength * pow(max(0, 1 - d), 2.2)
        }
    }

    /// 壁に沿った帯。+z へ向かって薄れる。`tuck` のぶんは壁の中に隠す
    static func strip(length: Float, reach: Float, strength: Float) -> ModelEntity? {
        let tuck: Float = 0.05, size = SIMD2(length, reach + tuck), rows = 24
        guard let model = model(columns: 4, rows: rows, size: size, alpha: { i in
            strength * pow(1 - max(0, (Float(i / 4) + 0.5) / Float(rows) * size.y - tuck) / reach, 2.2)
        }) else { return nil }
        let holder = entity(model)
        holder.position.z = size.y / 2 - tuck
        return holder
    }

    private static func model(columns: Int, rows: Int, size: SIMD2<Float>, alpha: (Int) -> Float) -> ModelComponent? {
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        for i in 0..<(columns * rows) {
            let a = min(max(alpha(i), 0), 1)
            for c in 0..<3 { pixels[i * 4 + c] = UInt8(color[c] * a * 255) }
            pixels[i * 4 + 3] = UInt8(a * 255)
        }
        guard let image = Textures.bitmap(pixels, columns, rows, alpha: .premultipliedLast),
              let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else { return nil }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: 1.0)
        material.writesDepth = false
        return ModelComponent(mesh: .generatePlane(width: size.x, depth: size.y), materials: [material])
    }

    /// 四角いぼかしを3回重ねる
    private static func blurred(_ source: [Float], _ columns: Int, _ rows: Int, radius: Int) -> [Float] {
        var result = source
        func pass(_ count: Int, _ lines: Int, _ index: (Int, Int) -> Int) {
            let width = Float(radius * 2 + 1)
            for line in 0..<lines {
                let values = (0..<count).map { result[index(line, $0)] }
                var sum = values.prefix(radius).reduce(0, +)
                for i in 0..<count {
                    if i + radius < count { sum += values[i + radius] }
                    if i - radius - 1 >= 0 { sum -= values[i - radius - 1] }
                    result[index(line, i)] = sum / width
                }
            }
        }
        for _ in 0..<3 {
            pass(columns, rows) { $0 * columns + $1 }
            pass(rows, columns) { $1 * columns + $0 }
        }
        return result
    }
}
