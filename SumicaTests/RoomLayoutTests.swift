import Foundation
import Testing
import simd
@testable import Sumica

/// 間取りの操作。どう動かしても、区画は重ならず、部屋からはみ出さず、小さくなりすぎない
struct RoomLayoutTests {
    /// 隣の辺に寄せるときの誤差が積もる分。1cm までは見逃す
    private let slack: Float = 0.011

    private func isSound(_ layout: RoomLayout) -> Bool {
        layout.zones.enumerated().allSatisfy { i, a in
            min(a.width, a.depth) >= RoomLayout.minimumZone - slack
                && a.x >= -slack && a.z >= -slack && a.maxX <= layout.width + slack && a.maxZ <= layout.depth + slack
                && layout.zones.dropFirst(i + 1).allSatisfy { b in
                    min(a.maxX, b.maxX) - max(a.x, b.x) <= slack || min(a.maxZ, b.maxZ) - max(a.z, b.z) <= slack
                }
        }
    }

    // MARK: - 見本

    @Test(arguments: RoomLayout.Preset.allCases) func 見本は区画がそろい家具が部屋に収まっている(preset: RoomLayout.Preset) {
        let layout = preset.layout
        #expect(layout.zones.map(\.kind) == AreaKind.allCases)
        #expect(layout.isValid)
        #expect(RoomLayout.widthRange.contains(layout.width) && RoomLayout.depthRange.contains(layout.depth))
        #expect(layout.items.allSatisfy { isInside($0, layout) })
    }

    // MARK: - 区画

    @Test func 指を戻せば元の間取りに戻る() {
        let layout = RoomLayout.initial, desk = layout.zone(.desk)!
        #expect(layout.moving(.desk, by: .zero, finger: desk.center).layout == layout)
    }

    @Test func 別の区画の上で離すと場所が入れ替わる() throws {
        let layout = RoomLayout.initial
        let desk = try #require(layout.zone(.desk)), bed = try #require(layout.zone(.bed))
        let moved = layout.moving(.desk, by: bed.center - desk.center, finger: bed.center)
        #expect(moved.partner == .bed)
        #expect(try #require(moved.layout.zone(.desk)).z > #require(moved.layout.zone(.bed)).z)
        #expect(isSound(moved.layout))
    }

    @Test func 部屋の広さは決めた範囲で止まる() {
        let wide = RoomLayout.initial.resized(width: 99, depth: 99)
        #expect(wide.width == RoomLayout.widthRange.upperBound && wide.depth == RoomLayout.depthRange.upperBound)
        #expect(isSound(RoomLayout.initial.resized(width: 0, depth: 0)))
    }

    @Test func 狭い部屋でも区画を足すか断るかのどちらかになる() {
        var layout = RoomLayout.initial.resized(width: 0, depth: 0)
        layout.zones.removeAll { $0.kind == .bath }
        let before = layout
        if layout.addZone(.bath) { #expect(layout.zone(.bath) != nil && isSound(layout)) } else { #expect(layout == before) }
    }

    @Test(arguments: RoomLayout.Preset.allCases) func でたらめに動かしても区画は崩れない(preset: RoomLayout.Preset) {
        var random = SeededRandom("zones-" + preset.rawValue)
        for _ in 0..<60 {
            var layout = preset.layout
            for _ in 0..<30 {
                let zone = layout.zones.randomElement(using: &random)!, other = layout.zones.randomElement(using: &random)!
                let delta = SIMD2(random.range(-3...3), random.range(-3...3))
                switch Int.random(in: 0..<5, using: &random) {
                case 0: layout = layout.moving(zone.kind, by: delta, finger: zone.center + delta).layout
                case 1: layout = layout.stretching(zone.kind, isRight: .random(using: &random), isBottom: .random(using: &random), by: delta)
                case 2: layout = layout.resized(width: random.range(2...7), depth: random.range(2...7))
                case 3: if zone.kind != other.kind { layout = layout.swapping(zone.kind, other.kind) }
                default:
                    if layout.zones.count > 1 { layout.zones.removeAll { $0.kind == zone.kind } }
                    _ = layout.addZone(zone.kind)
                }
                #expect(isSound(layout))
            }
        }
    }

    // MARK: - 家具

    private func isInside(_ item: RoomLayout.Item, _ layout: RoomLayout) -> Bool {
        let half = item.halfExtents
        return item.x - half.x >= -0.001 && item.z - half.y >= -0.001 && item.x + half.x <= layout.width + 0.001 && item.z + half.y <= layout.depth + 0.001
    }

    @Test func 区画と一緒に運んだ家具は減らず部屋からはみ出さない() {
        var random = SeededRandom("items")
        for preset in RoomLayout.Preset.allCases {
            for _ in 0..<5 {
                let layout = preset.layout, kind = AreaKind.allCases.randomElement(using: &random)!
                let shape = layout.stretching(kind, isRight: true, isBottom: true, by: SIMD2(random.range(-1...1), random.range(-1...1)))
                    .resized(width: random.range(2.6...6), depth: random.range(2.8...6.6))
                let next = layout.refitted(to: shape)
                #expect(next.zones == shape.zones)
                #expect(next.items.map(\.id) == layout.items.map(\.id))
                #expect(next.items.allSatisfy { isInside($0, next) })
            }
        }
    }

    @Test func 足した家具は水回りをまたがない() {
        let layout = RoomLayout.Preset.square.layout
        let chair = layout.openSpot(for: .chair), stool = layout.openSpot(for: .bathStool)
        #expect(layout.zones.filter(\.kind.isWet).allSatisfy { !$0.contains(chair.x, chair.z) })
        #expect(layout.zone(.bath)!.contains(stool.x, stool.z))
    }

    @Test(arguments: RoomLayout.Preset.allCases) func 見本のキッチンは自分の区画に置いてある(preset: RoomLayout.Preset) throws {
        let layout = preset.layout, zone = try #require(layout.zone(.kitchen))
        for kind in [FurnitureKind.kitchen, .fridge] {
            let item = try #require(layout.items.first { $0.kind == kind }), half = item.halfExtents
            #expect(item.x - half.x >= zone.x - 0.03 && item.x + half.x <= zone.maxX + 0.03)
            #expect(item.z - half.y >= zone.z - 0.03 && item.z + half.y <= zone.maxZ + 0.03)
        }
    }

    /// キッチンが無かったころの記録でも、あとから足せる
    @Test(arguments: RoomLayout.Preset.allCases) func キッチンの無い間取りに足すと家具も付く(preset: RoomLayout.Preset) throws {
        var old = preset.layout
        old.zones.removeAll { $0.kind == .kitchen }
        old.items.removeAll { $0.kind == .kitchen || $0.kind == .fridge }
        var next = old
        let isAdded = next.addZone(.kitchen)
        #expect(isAdded)
        next = old.refitted(to: next)
        next.furnish(.kitchen)
        #expect(isSound(next))
        let zone = try #require(next.zone(.kitchen)), item = try #require(next.items.first { $0.kind == .kitchen })
        #expect(zone.contains(item.x, item.z))
        #expect(isInside(item, next))
    }
}
