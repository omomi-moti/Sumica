import Foundation
import Metal
import RealityKit
import UIKit
import simd

/// 部屋の後ろの空。3D の中に描く。
/// 透明な背景で描いて SwiftUI の空に重ねると、部屋の輪郭に白い点が並ぶ
final class Backdrop {
    /// カメラに付ける
    let entity = Entity()

    private let sheet = ModelEntity(mesh: .generatePlane(width: 1, height: 1))
    private let stars = ModelEntity()
    private let texture: PixelTexture?
    private var painted: (sky: Sky, size: CGSize)?
    /// どの部屋よりも遠く、カメラに映る範囲（200m）より手前
    private static let distance: Float = 180

    init(device: (any MTLDevice)?) {
        texture = device.flatMap { PixelTexture(columns: 64, rows: 160, device: $0) }
        entity.position = [0, 0, -Self.distance]
        stars.position = [0, 0, 0.5]
        entity.addChild(sheet)
        entity.addChild(stars)
        for part in [sheet, stars] { part.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color.tint = .white
        stars.components.set(ModelComponent(mesh: .generateBox(size: 0), materials: [material]))
        if let texture { material.color = .init(tint: .white, texture: .init(texture.resource)) }
        sheet.model?.materials = [material]
    }

    /// 画角が変わっても、画面いっぱいに広げておく
    func fit(fov: Float, aspect: Float) {
        let height = 2 * Self.distance * tan(fov * .pi / 360) * 1.01
        sheet.scale = [height * aspect, height, 1]
        stars.scale = [height, height, 1]
    }

    /// 上から下への色の移り変わりと、部屋の背後のほのかな光を塗る。前と同じ空なら何もしない
    func paint(_ sky: Sky, size: CGSize) {
        guard size.width > 0, painted?.sky != sky || painted?.size != size else { return }
        if painted?.size != size { stars.model?.mesh = Self.starField(aspect: Float(size.width / size.height)) ?? .generateBox(size: 0) }
        painted = (sky, size)
        stars.isEnabled = sky.night > 0.02
        stars.components.set(OpacityComponent(opacity: sky.night * 0.7))

        guard let texture else { return }
        let glow = sky.sunColor.mixed(sky.bottom, 0.4).v, strength = 0.55 - 0.35 * sky.night
        texture.update { pixels in
            for row in 0..<texture.rows {
                let v = Float(row) / Float(texture.rows - 1), base = simd_mix(sky.top.v, sky.bottom.v, SIMD3(repeating: v))
                for column in 0..<texture.columns {
                    let u = Float(column) / Float(texture.columns - 1)
                    let away = simd_length(SIMD2((u - 0.5) * Float(size.width), (v - 0.46) * Float(size.height))) / 330
                    let color = simd_clamp(simd_mix(base, glow, SIMD3(repeating: strength * max(0, 1 - away))) * 255 + 0.5, SIMD3(repeating: 0), SIMD3(repeating: 255))
                    pixels[row * texture.columns + column] = SIMD4(UInt8(color.x), UInt8(color.y), UInt8(color.z), 255)
                }
            }
        }
    }

    /// 高さを 1 とした空に散らす、小さな丸
    private static func starField(aspect: Float) -> MeshResource? {
        var random = SeededRandom("stars"), positions: [SIMD3<Float>] = [], triangles: [UInt32] = []
        for _ in 0..<70 {
            let x: Float = (random.unit() - 0.5) * aspect, y: Float = 0.5 - pow(random.unit(), 1.6) * 0.8
            let center = SIMD3<Float>(x, y, 0), radius = random.range(0.0004...0.0014)
            let first = UInt32(positions.count)
            for corner in 0..<8 {
                let angle = Float(corner) * .pi / 4
                positions.append(center + radius * SIMD3<Float>(cos(angle), sin(angle), 0))
            }
            triangles += (1..<7).flatMap { [first, first + $0, first + $0 + 1] }
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = .init(positions)
        descriptor.primitives = .triangles(triangles)
        return try? .generate(from: [descriptor])
    }
}
