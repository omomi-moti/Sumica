import RealityKit
import Testing
import simd
@testable import Sumica

/// 部屋を重くしないための上限。超えたら、見た目を変える前に数を減らす（docs/architecture.md §3）
struct RenderWeightTests {
    private func stage(hour: Double, dirtiness: Double) -> RoomStage {
        let stage = RoomStage(layout: .initial)
        stage.hour = { hour }
        stage.dirtiness = { _ in dirtiness }
        stage.showLive()
        stage.settle()
        return stage
    }

    private func visible(_ root: Entity) -> [Entity] { root.isEnabled ? [root] + root.children.flatMap(visible) : [] }

    private func triangles(_ mesh: MeshResource) -> Int {
        mesh.contents.models.reduce(0) { $0 + $1.parts.reduce(0) { $0 + ($1.triangleIndices?.count ?? 0) / 3 } }
    }

    /// 描く部品の数と、三角形の数
    private func weight(_ root: Entity) -> (parts: Int, triangles: Int) {
        visible(root).reduce(into: (0, 0)) { sum, entity in
            guard let mesh = entity.components[ModelComponent.self]?.mesh else { return }
            sum.0 += 1
            sum.1 += triangles(mesh)
        }
    }

    /// いちばん重い、灯りが点いた汚れた部屋で数える。2026-12-31 の時点で、綿ぼこりを除いて498個、ぜんぶで46万枚（うち猫が4万4千枚）
    @Test func 部屋全体の重さは上限まで() async {
        let stage = stage(hour: 22, dirtiness: 0.6)
        await stage.cat.prepare()
        stage.settle()
        let room = weight(stage.root), dust = weight(stage.grains.root), cat = weight(stage.cat.entity)
        #expect(cat.triangles > 0, "猫が出ていないと、部屋の重さを軽く見てしまう")
        #expect(room.parts - dust.parts <= 600)
        #expect(dust.parts <= 500)
        #expect(room.triangles <= 500_000)
    }

    /// 家具は40個まで置けるので、1つが重いと部屋ごと重くなる。いま重いのは、部品なら本棚の59個、三角形ならすのこベッドの3万1千枚
    @Test func 家具1つの重さは上限まで() {
        var layout = RoomLayout.initial
        layout.items = FurnitureKind.allCases.map(layout.openSpot)
        // `RoomStage` の家具は、部屋を見せるまで消えている。消えた物は数えないので、部屋を組んだだけの物で数える
        for piece in RoomModel(layout: layout, kit: Kit()).furniture {
            let one = weight(piece.entity)
            #expect(one.triangles > 0, "\(piece.kind)")
            #expect(one.parts <= 100, "\(piece.kind)")
            #expect(one.triangles <= 35_000, "\(piece.kind)")
        }
    }

    @Test(arguments: [0.0, 0.6]) func 夜に照らす光源は決まった数まで(dirtiness: Double) {
        let stage = stage(hour: 22, dirtiness: dirtiness)
        let lights = visible(stage.root).filter { $0.components.has(PointLightComponent.self) && $0 !== stage.flare }
        #expect(!lights.isEmpty)
        #expect(lights.count <= LampLight.limit)
    }

    @Test func 昼は灯りを点けない() {
        let stage = stage(hour: 12, dirtiness: 0)
        #expect(visible(stage.root).allSatisfy { !$0.components.has(PointLightComponent.self) })
    }

    /// まとめて描く `MeshInstancesComponent` は、端末が忙しいとアプリごと落ちる（docs/architecture.md §3）。
    /// 1粒ずつ描くので、影を落とさず、形を使い回して軽くする
    @Test func 綿ぼこりはまとめて描かず影も落とさない() {
        let stage = stage(hour: 12, dirtiness: 0.6)
        let shown = stage.states.values.flatMap(\.grains).count { stage.grains[$0.index].scale > 0 }
        let parts = visible(stage.grains.root).filter { $0.components.has(ModelComponent.self) }
        #expect(shown > 100)
        #expect(parts.count == shown)
        #expect(parts.allSatisfy { !$0.components.has(MeshInstancesComponent.self) })
        #expect(parts.allSatisfy { $0.components[DynamicLightShadowComponent.self]?.castsShadow == false })
        #expect(Set(parts.compactMap { $0.components[ModelComponent.self].map { ObjectIdentifier($0.mesh) } }).count <= 3)
    }

    @Test func 綺麗な部屋に綿ぼこりは残らない() {
        #expect(visible(stage(hour: 12, dirtiness: 0).grains.root).allSatisfy { !$0.components.has(ModelComponent.self) })
    }

    @Test func 球は細かくしすぎない() throws {
        let kit = Kit(), root = Entity()
        for size: Float in [0.03, 0.8] {
            let ball = kit.ball(SIMD3(repeating: size), Palette.white, in: root)
            #expect(try triangles(#require(ball.model).mesh) < 3_000)
        }
    }
}

/// 夜の灯りの選び方
struct LampLightTests {
    @Test func 明るい順に選ぶ() {
        let spots = LampLight.spots((1...6).map { (SIMD3(Float($0) * 5, 1, 0), Float($0) * 1_000, Palette.marigold) })
        #expect(spots.map(\.position.x) == [30, 25, 20])
    }

    @Test func 近くの天井の灯りは1つにまとめる() {
        let spots = LampLight.spots([([0, 1.7, 0], 9_000, nil), ([2, 1.7, 0], 9_000, nil), ([9, 1.7, 0], 9_000, nil)])
        #expect(spots.map(\.position.x) == [1, 9])
    }

    @Test func 天井の灯りの並び順が変わっても同じ場所を照らす() {
        let lamps: [(position: SIMD3<Float>, intensity: Float, color: RGB?)] = [([0, 1.7, 0], 9_000, nil), ([2, 1.7, 1], 9_000, nil), ([3, 1.7, 3], 7_000, nil)]
        #expect(LampLight.spots(lamps) == LampLight.spots(lamps.reversed()))
    }

    @Test func 点いていない灯りは数えない() {
        #expect(LampLight.spots([([0, 1, 0], 0, Palette.marigold), ([0, 1, 0], 0, nil)]).isEmpty)
    }
}

struct SkyTests {
    /// 環境光は1日で一周する。0時に巻き戻すと、一瞬だけ昼の光が差す
    @Test func 日付をまたいでも昼の光を通らない() {
        let before = Sky.at(hour: 23.99), after = Sky.at(hour: 0.01)
        for t: Float in [0.25, 0.5, 0.75] {
            let phase = before.mixed(after, t).phase
            #expect(abs((phase - 3).remainder(dividingBy: 4)) < 0.01)
        }
    }

    @Test func 環境光は1日を通して急に変わらない() {
        for minute in 0..<1440 {
            let a = Sky.at(hour: Double(minute) / 60).phase, b = Sky.at(hour: Double(minute + 1) / 60).phase
            #expect(abs((b - a).remainder(dividingBy: 4)) < 0.02, "\(minute / 60)時\(minute % 60)分")
        }
    }
}
