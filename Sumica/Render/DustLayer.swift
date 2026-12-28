import Metal
import RealityKit
import UIKit
import simd

/// 1区画ぶんの埃の膜。
/// 指や道具が通った場所をマスクに記録し、テクスチャとして床に貼る。
final class DustLayer {
    let columns: Int
    let rows: Int
    let entity: ModelEntity

    private let size: SIMD2<Float>
    /// 1 = 埃が残っている / 0 = 拭き取った
    private var mask: [Float]
    /// 拭いた直後の濡れ
    private var wet: [Float]
    private let grain: [Float]

    private let texture: PixelTexture
    private var isWet = false
    /// 拭いた跡があるか。なければ、戻すところを探さない
    private var isWiped = false
    private var needsRender = true
    private var renderedLevel: Float = -1

    init?(kind: AreaKind, width: Float, depth: Float, device: any MTLDevice) {
        size = SIMD2(width, depth)
        // 転送の都合で横を 64 の倍数にそろえる
        columns = max(64, Int((width * 72 / 64).rounded(.up)) * 64)
        rows = max(32, Int(depth * 72))

        guard let texture = PixelTexture(columns: columns, rows: rows, device: device) else { return nil }
        self.texture = texture

        mask = [Float](repeating: 1, count: columns * rows)
        wet = [Float](repeating: 0, count: columns * rows)
        grain = Self.makeGrain(kind: kind, columns: columns, rows: rows)

        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: .white, texture: .init(texture.resource))
        material.blending = .transparent(opacity: .init(scale: 1, texture: .init(texture.resource)))
        material.roughness = 1.0
        material.metallic = 0.0
        entity = ModelEntity(mesh: .generatePlane(width: width, depth: depth), materials: [material])
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
    }

    func fits(width: Float, depth: Float) -> Bool { simd_distance(size, [width, depth]) < 0.001 }

    // MARK: - 拭く

    /// `point` は区画内の正規化座標、`radius` はメートル
    func wipe(at point: SIMD2<Float>, radius: Float) {
        let cell = size / SIMD2(Float(columns), Float(rows))
        let center = point * size
        let x0 = max(0, Int((center.x - radius) / cell.x)), x1 = min(columns - 1, Int((center.x + radius) / cell.x))
        let y0 = max(0, Int((center.y - radius) / cell.y)), y1 = min(rows - 1, Int((center.y + radius) / cell.y))
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            for x in x0...x1 {
                let d = simd_distance(SIMD2(Float(x) + 0.5, Float(y) + 0.5) * cell, center) / radius
                guard d < 1 else { continue }
                let i = y * columns + x
                // 縁を柔らかくする
                let cleaned = Ease.smooth(1, 0.72, d)
                mask[i] = min(mask[i], 1 - cleaned)
                wet[i] = max(wet[i], cleaned)
            }
        }
        isWet = true
        isWiped = true
        needsRender = true
    }

    /// 中心から外へ晴れていく仕上げ。`radius` より内側を消す
    func clear(from point: SIMD2<Float>, radius: Float) {
        let cell = size / SIMD2(Float(columns), Float(rows))
        let center = point * size
        for y in 0..<rows {
            for x in 0..<columns {
                let d = simd_distance(SIMD2(Float(x) + 0.5, Float(y) + 0.5) * cell, center)
                let i = y * columns + x
                mask[i] = min(mask[i], Ease.smooth(radius - 0.35, radius, d))
            }
        }
        isWiped = true
        needsRender = true
    }

    func reset() {
        for i in mask.indices { mask[i] = 1 }
        isWiped = false
        needsRender = true
    }

    /// 拭きかけで手を離したとき、ゆっくり元に戻す
    func settle(_ dt: Float) -> Bool {
        guard isWiped else { return false }
        var changed = false
        for i in mask.indices where mask[i] < 1 {
            mask[i] = min(1, mask[i] + dt * 1.2)
            changed = true
        }
        isWiped = changed
        if changed { needsRender = true }
        return changed
    }

    var coverage: Float {
        1 - mask.reduce(0, +) / Float(mask.count)
    }

    func maskValue(at point: SIMD2<Float>) -> Float {
        let x = min(max(Int(point.x * Float(columns)), 0), columns - 1)
        let y = min(max(Int(point.y * Float(rows)), 0), rows - 1)
        return mask[y * columns + x]
    }

    // MARK: - 描画

    func update(level: Float, dt: Float) {
        if isWet {
            var remains = false
            let decay = exp(-dt * 2.6)
            for i in wet.indices where wet[i] > 0 {
                wet[i] *= decay
                if wet[i] < 0.02 { wet[i] = 0 } else { remains = true }
            }
            isWet = remains
            needsRender = true
        }
        if abs(level - renderedLevel) > 0.003 { needsRender = true }
        guard needsRender else { return }
        needsRender = false
        renderedLevel = level
        entity.isEnabled = level > 0.004 || isWet

        let dust = Palette.dirty.mixed(RGB(0xA39E97), 0.35).v * 255
        texture.update { pixels in
            for i in 0..<(columns * rows) {
                let amount = min(1, level * (0.75 + 0.9 * grain[i])) * mask[i]
                let sheen = wet[i] * 0.34
                let alpha = max(amount, sheen)
                let whiteness = alpha > 0 ? sheen / (sheen + amount) : 0
                let speck = 1 - 0.38 * grain[i] * grain[i]
                let color = simd_mix(dust * speck, SIMD3(repeating: 255), SIMD3(repeating: whiteness))
                pixels[i] = SIMD4(UInt8(color.x), UInt8(color.y), UInt8(color.z), UInt8(alpha * 255))
            }
        }
    }

    /// 区画全体に均一に散る粒状感。場所による濃淡（グラデーション）は付けない
    private static func makeGrain(kind: AreaKind, columns: Int, rows: Int) -> [Float] {
        var random = SeededRandom("grain-" + kind.rawValue)
        var result = (0..<(columns * rows)).map { _ in random.unit() * 0.45 }
        for _ in 0..<(columns * rows / 60) {
            let cx = random.unit() * Float(columns), cy = random.unit() * Float(rows)
            let r = random.range(0.8...2.8)
            let strength = random.range(0.4...1)
            for y in max(0, Int(cy - r))...min(rows - 1, Int(cy + r)) {
                for x in max(0, Int(cx - r))...min(columns - 1, Int(cx + r)) {
                    let d = simd_distance(SIMD2(Float(x), Float(y)), SIMD2(cx, cy)) / r
                    if d < 1 { result[y * columns + x] = max(result[y * columns + x], strength * (1 - d * d)) }
                }
            }
        }
        return result
    }
}
