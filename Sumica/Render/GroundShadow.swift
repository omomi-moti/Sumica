import RealityKit
import UIKit
import simd

/// 台座の下に落ちるやわらかい影。台座の形に沿わせ、縁のすぐ下を濃くして、模型が台の上に置いてあるように見せる
final class GroundShadow {
    let entity = ModelEntity()

    private var size: SIMD2<Float>?
    private var color: RGB?
    /// 台座の底より少し下
    static let height: Float = -0.50
    /// 台座の外へにじむ幅
    private static let reach: Float = 1.5

    init() {
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        entity.position.y = Self.height
        entity.isEnabled = false
    }

    /// `size` は台座の幅と奥行き
    func fit(_ size: SIMD2<Float>) {
        guard self.size != size, let texture = Self.texture(around: size) else { return }
        self.size = size
        let full = size + SIMD2(repeating: Self.reach * 2)
        var material = UnlitMaterial()
        material.color = .init(tint: (color ?? Palette.pureBlack).uiColor, texture: .init(texture))
        material.blending = .transparent(opacity: 1.0)
        // 部屋とガレージの影は同じ高さで重なる。奥行きを書き込むと、重なった所に境目とちらつきが出る
        material.writesDepth = false
        entity.model = ModelComponent(mesh: .generatePlane(width: full.x, depth: full.y), materials: [material])
    }

    /// 影にも空の色を少し映す。真っ黒だと、背景から浮いて汚れに見える
    func tint(under sky: Sky) {
        let next = RGB(sky.bottom.v * 0.13 + 0.008)
        guard color != next, var material = entity.model?.materials.first as? UnlitMaterial else { return }
        color = next
        material.color.tint = next.uiColor
        entity.model?.materials = [material]
    }

    func fade(to opacity: Float) {
        entity.isEnabled = opacity > 0.001
        if entity.components[OpacityComponent.self]?.opacity != opacity { entity.components.set(OpacityComponent(opacity: opacity)) }
    }

    /// 白に透明度だけを描き、色はあとから付ける
    private static func texture(around size: SIMD2<Float>) -> TextureResource? {
        let side = 192, full = size + SIMD2(repeating: reach * 2)
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let p = (SIMD2(Float(x), Float(y)) + 0.5) / Float(side) * full - full / 2
                let away = simd_length(simd_max(simd_abs(p) - size / 2 + 0.1, .zero)) / reach
                guard away < 1 else { continue }
                let shade = UInt8((0.75 * exp(-away * 5.5) + 0.25 * (1 - away) * (1 - away)) * 255)
                for i in 0..<4 { pixels[(y * side + x) * 4 + i] = shade }
            }
        }
        guard let image = Textures.bitmap(pixels, side, side, alpha: .premultipliedLast) else { return nil }
        return try? TextureResource(image: image, options: .init(semantic: .color))
    }
}
