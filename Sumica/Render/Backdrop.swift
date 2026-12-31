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
    /// 画素ごとの、背後の光の強さと、隅の落とし方と、縞を消すための散らし。画面の大きさが変わったときだけ求める
    private var shape: [SIMD3<Float>] = []
    /// どの部屋よりも遠く、カメラに映る範囲（200m）より手前
    private static let distance: Float = 180

    init(device: (any MTLDevice)?) {
        texture = device.flatMap { PixelTexture(columns: 128, rows: 256, device: $0) }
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

    /// 上から下への色の移り変わりと、部屋の背後にひろがる光を塗る。前と同じ空なら何もしない
    func paint(_ sky: Sky, size: CGSize) {
        guard size.width > 0, painted?.sky != sky || painted?.size != size else { return }
        if painted?.size != size {
            stars.model?.mesh = Self.starField(aspect: Float(size.width / size.height)) ?? .generateBox(size: 0)
            if let texture { shape = Self.shape(columns: texture.columns, rows: texture.rows, size: size) }
        }
        painted = (sky, size)
        stars.isEnabled = sky.night > 0.02
        stars.components.set(OpacityComponent(opacity: sky.night * 0.7))

        guard let texture else { return }
        let top = sky.top.v * 255, bottom = sky.bottom.v * 255, halo = sky.halo.v * 255, strength = sky.haloStrength
        texture.update { pixels in
            for row in 0..<texture.rows {
                let base = simd_mix(top, bottom, SIMD3(repeating: Ease.smooth(0.05, 0.95, (Float(row) + 0.5) / Float(texture.rows))))
                for i in (row * texture.columns)..<((row + 1) * texture.columns) {
                    let color = simd_mix(base, halo, SIMD3(repeating: strength * shape[i].x)) * shape[i].y + shape[i].z
                    let byte = SIMD3<UInt8>(simd_clamp(color, .zero, SIMD3(repeating: 255)))
                    pixels[i] = SIMD4(byte, 255)
                }
            }
        }
    }

    private static func shape(columns: Int, rows: Int, size: CGSize) -> [SIMD3<Float>] {
        // 部屋の大きさに合わせた、光の届く広さ
        let reach = 0.82 * Float(min(size.width, size.height * 0.62))
        return (0..<columns * rows).map { i in
            let x = i % columns, y = i / columns
            let u = (Float(x) + 0.5) / Float(columns) - 0.5, v = (Float(y) + 0.5) / Float(rows) - 0.47
            let away = simd_length(SIMD2(u * Float(size.width), v * Float(size.height) * 0.9)) / reach
            return [exp(-away * away * 1.6), 1 - 0.16 * Ease.smooth(0.9, 1.9, away), 0.5 + Float((x * 73 + y * 151) % 7) / 7 - 0.43]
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
