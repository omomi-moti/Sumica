import RealityKit
import UIKit
import simd

/// 部屋じゅうの綿ぼこり。1粒を1つの部品で描く。
///
/// `MeshInstancesComponent` でまとめて描かない。RealityKit が中で持つバッファを描いている途中に捨てることがあり、
/// 端末が忙しいとアプリごと落ちる（docs/architecture.md §3）
final class DustGrains {
    /// 1粒の置き方。大きさが 0 なら見えない
    struct Pose: Equatable {
        var position: SIMD3<Float> = .zero
        var turn = simd_quatf(angle: 0, axis: [0, 1, 0])
        var scale: Float = 0
    }

    let root = Entity()
    private var poses: [Pose] = []
    private var entities: [ModelEntity] = []
    private var variants: [Int] = []

    /// 集まってできる埃の玉（`DustBall`）を、そのまま小さくした形にする。同じ形の粒は、形と色を使い回す
    private static let looks: [ModelComponent] = [(Float(1), RGB(0xA29C94)), (0.82, RGB(0x928D86)), (0.62, RGB(0x7E7972))].enumerated().map { index, look in
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: look.1.uiColor)
        material.roughness = 1.0
        material.metallic = 0.0
        return ModelComponent(mesh: Sculpt.fluff(balls: 4 - index, size: look.0).makeMesh() ?? .generateBox(size: 0.02), materials: [material])
    }

    /// 粒を入れ替える。`variants` は粒ごとの形の番号で、並び順がそのまま粒の番号になる
    func reset(_ variants: [Int]) {
        poses = [Pose](repeating: Pose(), count: variants.count)
        for entity in entities { entity.isEnabled = false }
        // 家具を動かしただけのときは、作り直さない
        guard variants != self.variants else { return }
        self.variants = variants
        for entity in entities { entity.removeFromParent() }
        entities = variants.map { variant in
            let entity = ModelEntity()
            entity.model = Self.looks[variant]
            // 小さすぎて影は見えないのに、数が多く、描く重さが倍近くになる
            entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            entity.isEnabled = false
            root.addChild(entity)
            return entity
        }
    }

    subscript(index: Int) -> Pose {
        get { poses[index] }
        set {
            guard poses[index] != newValue else { return }
            poses[index] = newValue
            entities[index].isEnabled = newValue.scale > 0
            guard newValue.scale > 0 else { return }
            entities[index].transform = Transform(scale: SIMD3(repeating: newValue.scale), rotation: newValue.turn, translation: newValue.position)
        }
    }
}
