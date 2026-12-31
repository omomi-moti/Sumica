import RealityKit
import UIKit
import simd

/// 部屋じゅうの綿ぼこり。数百個あるので、同じ形どうしをまとめて描く。
/// 1粒ずつ部品にすると、粒の数だけ描く命令が出て、汚れた部屋ほど重くなる
final class DustGrains {
    /// 1粒の置き方。大きさが 0 なら見えない
    struct Pose: Equatable {
        var position: SIMD3<Float> = .zero
        var turn = simd_quatf(angle: 0, axis: [0, 1, 0])
        var scale: Float = 0

        var matrix: simd_float4x4 { Transform(scale: SIMD3(repeating: scale), rotation: turn, translation: position).matrix }
    }

    let root = Entity()
    private var poses: [Pose] = []
    /// 形ごとの、描く部品と、受け持つ粒の番号
    private var groups: [(entity: ModelEntity, data: LowLevelInstanceData, members: [Int])] = []
    private var variants: [Int] = []
    private var changed = Set<Int>()

    /// 集まってできる埃の玉（`DustBall`）を、そのまま小さくした形にする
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
        changed = Set(Self.looks.indices)
        // 家具を動かしただけのときは、作り直さない
        guard variants != self.variants else { return }
        self.variants = variants
        for group in groups { group.entity.removeFromParent() }
        groups = Self.looks.enumerated().compactMap { index, look in
            let members = variants.indices.filter { variants[$0] == index }
            guard !members.isEmpty, let data = try? LowLevelInstanceData(instanceCount: members.count),
                  let instances = try? MeshInstancesComponent(mesh: look.mesh, instances: data, bounds: BoundingBox(min: [-9, -1, -9], max: [9, 4, 9]))
            else { return nil }
            let entity = ModelEntity()
            entity.model = look
            entity.components.set(instances)
            // 小さすぎて影は見えないのに、数が多く、描く重さが倍近くになる
            entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            root.addChild(entity)
            return (entity, data, members)
        }
    }

    subscript(index: Int) -> Pose {
        get { poses[index] }
        set {
            guard poses[index] != newValue else { return }
            poses[index] = newValue
            changed.insert(variants[index])
        }
    }

    /// 動いた形だけ、置き方を送り直す
    func flush() {
        guard !changed.isEmpty else { return }
        for group in groups where group.members.first.map({ changed.contains(variants[$0]) }) == true {
            // 見える粒だけを前に詰める
            let shown = group.members.filter { poses[$0].scale > 0 }
            group.entity.isEnabled = !shown.isEmpty
            guard !shown.isEmpty else { continue }
            group.data.instanceCount = shown.count
            group.data.replaceMutableTransforms { transforms in
                for (i, index) in shown.enumerated() { transforms[i] = poses[index].matrix }
            }
        }
        changed = []
    }
}
