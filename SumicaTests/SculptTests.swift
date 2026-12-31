import RealityKit
import Testing
import simd
@testable import Sumica

/// 計算で作る形と、それで組んだ家具
@MainActor
struct SculptTests {
    /// 面が表を向いた閉じた形なら、囲む体積は正になる。裏返っていると、画面では穴があいて見える
    private func volume(_ sculpt: Sculpt) -> Float {
        stride(from: 0, to: sculpt.triangles.count, by: 3).reduce(0) { sum, i in
            let p = (0..<3).map { sculpt.positions[Int(sculpt.triangles[i + $0])] }
            return sum + simd_dot(p[0], simd_cross(p[1], p[2])) / 6
        }
    }

    @Test func 塊の体積は元の箱より少し小さい() {
        let v = volume(.pad([1, 0.5, 0.8], corner: 0.05, edge: 0.05))
        #expect(v > 0.38 && v < 0.4)
    }

    @Test func 角を丸めない箱も表を向く() {
        for size: SIMD3<Float> in [[1, 0.5, 0.2], [0.2, 1, 0.5], [0.5, 0.2, 1]] { #expect(abs(volume(.block(size, r: 0.002, at: .zero)) - 0.1) < 0.0001) }
    }

    @Test func 円柱の体積が合う() {
        let v = volume(.lathe([[0, 0], [0.5, 0], [0.5, 1], [0, 1]], round: 0.001, around: 64))
        #expect(abs(v - .pi * 0.25) < 0.01)
    }

    @Test func 管と布も表を向く() {
        #expect(volume(.tube([[0, 0, 0], [0, 0.5, 0.1], [0.2, 1, 0]], 0.05)) > 0)
        #expect(volume(.cloth(8, 8, thickness: 0.05) { u, v in [v, 0, u] }) > 0)
    }

    @Test func 綿ぼこりも表を向く() { #expect(volume(.fluff(balls: 4, size: 1)) > 0) }

    @Test(arguments: FurnitureKind.allCases)
    func 形に欠けた値がない(kind: FurnitureKind) {
        for part in piece(kind).parts {
            guard case .sculpt(let sculpt) = part.shape else { continue }
            #expect(sculpt.positions.allSatisfy { simd_length($0).isFinite })
            #expect(sculpt.normals.allSatisfy { abs(simd_length($0) - 1) < 0.01 })
        }
    }

    /// はみ出すと、壁や隣の家具にめり込む。葉だけは上で広がってよい
    @Test(arguments: FurnitureKind.allCases.filter { $0 != .plant && $0 != .umbellata && $0 != .monstera })
    func 家具は置く広さに収まる(kind: FurnitureKind) {
        let half = kind.footprint / 2 + 0.05
        for bounds in piece(kind).solids.map(\.bounds) {
            #expect(bounds.min.x > -half.x && bounds.max.x < half.x && bounds.min.z > -half.y && bounds.max.z < half.y)
            #expect(bounds.min.y > -0.03)
        }
    }

    /// 物が乗る高さが実際の形とずれると、埃や小物や猫が浮く
    @Test(arguments: FurnitureKind.allCases)
    func 物が乗る面のすぐ近くに形がある(kind: FurnitureKind) {
        let piece = piece(kind)
        for surface in piece.surfaces {
            let steps: [Float] = [0.25, 0.4, 0.6, 0.75]
            let tops = steps.flatMap { u in steps.compactMap { v in
                piece.surfaceHeight(surface.minX + (surface.maxX - surface.minX) * u, surface.minZ + (surface.maxZ - surface.minZ) * v)
            } }
            #expect(tops.contains { abs($0 - surface.y) < 0.06 })
        }
    }

    /// 乗る面を書き忘れると、猫がそこへ行かなくなるか、床の高さで座る
    @Test func 猫が乗る家具には物が乗る面がある() {
        for kind in FurnitureKind.allCases where kind.family.spec.catSits { #expect(!piece(kind).surfaces.isEmpty) }
    }

    /// 小物の場所は、もとの机に合わせて決め、形違いでは大きさの比で縮める。もとの机で空いていても、形違いでは飾りに刺さることがある
    @Test func 散らかった小物が机の飾りに刺さらない() throws {
        let kit = Kit(), steps: [Float] = [0.1, 0.3, 0.5, 0.7, 0.9]
        for kind in FurnitureFamily.desk.variants {
            let layout = RoomLayout(width: 3, depth: 3, zones: [.init(kind: .desk, x: 0, z: 0, width: 3, depth: 3)], items: [.init(kind, [1.5, 1.5])])
            let model = RoomModel(layout: layout, kit: kit)
            let desk = try #require(model.furniture.first), top = try #require(desk.surfaces.first).y
            // 天板や棚は机の一部なので数えない。棚の下に小物が入るのはかまわない
            let ornaments = desk.solids.filter { $0.bounds.min.y > top - 0.03 }
            for clutter in try #require(model.zones[.desk]).clutter where clutter.host != nil {
                let bounds = clutter.entity.visualBounds(relativeTo: clutter.entity)
                let near = ornaments.filter { $0.bounds.min.y < top + bounds.max.y }
                let heights = steps.flatMap { u in steps.flatMap { v in
                    let p = clutter.home + clutter.entity.orientation.act([bounds.min.x + bounds.extents.x * u, 0, bounds.min.z + bounds.extents.z * v])
                    let spot = desk.local(p.x, p.z)
                    // 頭の上に張り出したスタンドの傘などは、ぶつからない
                    return near.compactMap { $0.top(spot.x, spot.y) }.map { $0 - top }.filter { $0 < 0.35 }
                } }
                // キーボードや敷物のような、平たい物には乗ってよい
                #expect(heights.allSatisfy { $0 < 0.03 }, "\(kind.name)の\(clutter.kind)")
            }
        }
    }

    /// 組み立てには時間がかかるので、1種類につき1度だけ作る
    private static let pieces = { let kit = Kit(); return Dictionary(uniqueKeysWithValues: FurnitureKind.allCases.map { ($0, FurnitureBuilder(kit: kit).make(.init($0, .zero))) }) }()
    private func piece(_ kind: FurnitureKind) -> Furniture { Self.pieces[kind]! }
}
