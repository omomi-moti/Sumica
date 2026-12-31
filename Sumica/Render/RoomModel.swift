import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 1区画ぶんの床と、そこに散らかる小物
final class ZoneModel {
    let kind: AreaKind
    let rect: FloorRect
    var clutter: [Clutter] = []

    init(kind: AreaKind, rect: FloorRect) {
        self.kind = kind
        self.rect = rect
    }
}

enum ClutterKind {
    case mug, paper, pen, cable, books
    case shirt, bag, sock
    case pillow, magazine, pajamas
    case dishes, bottle, towel
    case roll
}

/// 汚れ度が上がると現れる小物
final class Clutter {
    let kind: ClutterKind
    let entity = Entity()
    let threshold: Float
    /// 乗せたい家具と、その上での位置。家具が無ければ床に置く
    let host: (kind: FurnitureKind, offset: SIMD2<Float>)?
    let floor: SIMD2<Float>
    let turn: Float
    var home: SIMD3<Float> = .zero
    /// 0 = 無い / 1 = 置かれている
    var presence: Float = 0
    var isShown = false
    /// 掃除中に片付いた。区画全体が綺麗になるまで出さない
    var isTidied = false

    init(kind: ClutterKind, threshold: Float, host: (kind: FurnitureKind, offset: SIMD2<Float>)?, floor: SIMD2<Float>, turn: Float) {
        self.kind = kind
        self.threshold = threshold
        self.host = host
        self.floor = floor
        self.turn = turn
    }
}

/// カメラ側に来ると沈む壁
struct Wall {
    let entity: Entity
    let normal: SIMD3<Float>
}

/// `RoomLayout` から組み立てた部屋の模型
final class RoomModel {
    static let wallHeight: Float = 2.3
    /// 埃の膜を敷く高さ。ラグより上、家具より下
    static let dustHeight: Float = 0.034

    let root = Entity()
    let bounds: FloorRect
    private(set) var zones: [AreaKind: ZoneModel] = [:]
    private(set) var walls: [Wall] = []
    let partitions = Entity()
    /// 低い間仕切りが立つ所
    private(set) var fences: [FloorRect] = []
    private static let fenceHeight: Float = 0.42
    /// 床に立つ物の、足元の高さ
    static let floorHeight: Float = 0.02
    private(set) var furniture: [Furniture] = []
    private var shellLamps: [Lamp] = []
    private var layout: RoomLayout
    private let kit: Kit

    /// 同時に照らせる数には限りがあるので、明るい順に並べる。画面のわずかな光に、部屋の明かりの枠を取られないようにする
    var lamps: [Lamp] { (shellLamps + furniture.flatMap(\.lamps)).sorted { $0.intensity > $1.intensity } }

    /// `old` を渡すと、変わっていない家具と小物を引き継ぐ。メッシュを作る時間がほとんどを占めるため
    init(layout: RoomLayout, kit: Kit, reusing old: RoomModel? = nil) {
        self.layout = layout
        self.kit = kit
        // 部屋の中心を原点に置く
        bounds = FloorRect(minX: -layout.width / 2, maxX: layout.width / 2, minZ: -layout.depth / 2, maxZ: layout.depth / 2)
        for zone in layout.zones {
            zones[zone.kind] = ZoneModel(kind: zone.kind, rect: rect(of: zone))
        }
        buildShell()
        for zone in zones.values {
            if let clutter = old?.zones[zone.kind]?.clutter {
                zone.clutter = clutter
                for clutter in clutter { root.addChild(clutter.entity) }
            } else {
                buildClutter(zone)
            }
        }
        var spare = old?.furniture ?? []
        for item in layout.items {
            let index = spare.firstIndex { $0.id == item.id && $0.swatch == item.swatch }
                ?? spare.firstIndex { piece in piece.kind == item.kind && piece.swatch == item.swatch && !layout.items.contains { $0.id == piece.id } }
            insert(item, reusing: index.map { spare.remove(at: $0) })
        }
        relink()
    }

    private func rect(of zone: RoomLayout.Zone) -> FloorRect {
        FloorRect(minX: bounds.minX + zone.x, maxX: bounds.minX + zone.maxX, minZ: bounds.minZ + zone.z, maxZ: bounds.minZ + zone.maxZ)
    }

    // MARK: - 家具の出し入れ

    func position(of item: RoomLayout.Item) -> SIMD3<Float> {
        // 敷物どうしがちらつかないよう、敷いた順にわずかに重ねる
        let order = Float(layout.items.firstIndex { $0.id == item.id } ?? 0)
        return [bounds.minX + item.x, item.kind.isFlat && item.kind != .entrance ? 0.002 + order * 0.0002 : 0, bounds.minZ + item.z]
    }

    private func insert(_ item: RoomLayout.Item, reusing old: Furniture? = nil) {
        let piece = old ?? FurnitureBuilder(kit: kit).make(item)
        piece.adopt(item)
        piece.home = position(of: item)
        piece.entity.position = piece.home
        piece.facing = simd_quatf(angle: item.turn, axis: [0, 1, 0])
        piece.entity.orientation = piece.facing
        root.addChild(piece.entity)
        furniture.append(piece)
    }

    func piece(_ id: UUID) -> Furniture? { furniture.first { $0.id == id } }

    /// 家具だけが変わったときの差分更新。壁や床は作り直さない
    func applyItems(_ next: RoomLayout) {
        let old = layout
        layout = next
        for piece in furniture where !next.items.contains(where: { $0.id == piece.id }) { piece.entity.removeFromParent() }
        furniture.removeAll { piece in !next.items.contains { $0.id == piece.id } }
        for item in next.items {
            let before = old.items.first { $0.id == item.id }
            if let piece = piece(item.id), before?.swatch == item.swatch {
                piece.home = position(of: item)
                piece.facing = simd_quatf(angle: item.turn, axis: [0, 1, 0])
            } else {
                piece(item.id)?.entity.removeFromParent()
                furniture.removeAll { $0.id == item.id }
                insert(item)
            }
        }
        relink()
    }

    /// 家具と区画の対応、埃の読み取り位置、小物の置き場所を決め直す
    func relink() {
        for piece in furniture {
            piece.zone = zones.values.first { $0.rect.contains(piece.home.x, piece.home.z) }?.kind
            guard let zone = piece.zone.flatMap({ zones[$0] }) else { continue }
            for part in piece.parts {
                let p = piece.home + piece.facing.act(part.entity.position(relativeTo: piece.entity))
                let uv = zone.rect.uv(of: p)
                part.samples = [uv, uv + [0.03, 0], uv - [0.03, 0], uv + [0, 0.08], uv - [0, 0.08]].map { simd_clamp($0, [0, 0], [1, 1]) }
            }
        }
        for zone in zones.values {
            for clutter in zone.clutter {
                var p = zone.rect.point(clutter.floor.x, clutter.floor.y)
                var turn = clutter.turn
                if let host = clutter.host, let piece = furniture.first(where: { $0.kind.family == host.kind.family && $0.zone == zone.kind }) {
                    // 形違いは大きさが違うので、置く場所も合わせて縮める
                    let offset = host.offset * piece.kind.footprint / host.kind.footprint
                    p = piece.home + piece.facing.act([offset.x, 0, offset.y])
                    let front = piece.facing.act([0, 0, 1])
                    turn += atan2(front.x, front.z)
                }
                p.y = surfaceHeight(p.x, p.z) ?? 0.022
                clutter.home = p
                clutter.entity.position = p
                clutter.entity.orientation = simd_quatf(angle: turn, axis: [0, 1, 0])
            }
        }
    }

    /// その位置に家具の面があれば、いちばん高いものを返す
    func surfaceHeight(_ x: Float, _ z: Float) -> Float? {
        furniture.compactMap { $0.surfaceHeight(x, z) }.max()
    }

    /// 床・家具・間仕切りのうち、その位置でいちばん上に見える面の高さ
    func top(_ x: Float, _ z: Float) -> Float {
        let fence = fences.contains { $0.contains(x, z) } ? Self.fenceHeight : 0
        return furniture.reduce(max(Self.floorHeight, fence)) { max($0, $1.obstacleHeight(x, z) ?? 0) }
    }

    /// 道具の頭を置いても、どの家具にもめり込まない高さ
    func clearance(_ x: Float, _ z: Float) -> Float {
        let reach = MopPath.head.x / 2
        var top = Self.dustHeight
        for dx in [-reach, 0, reach] {
            for dz in [-reach, 0, reach] { for piece in furniture { top = max(top, piece.obstacleHeight(x + dx, z + dz) ?? 0) } }
        }
        return top
    }

    // MARK: - 台座・床・壁

    private func buildShell() {
        let b = bounds, margin: Float = 0.2
        kit.box([b.width + margin * 2, 0.42, b.depth + margin * 2], Palette.slab, at: [0, -0.235, 0], r: 0.1, in: root)
        buildNamePlate()
        kit.floor([b.width, b.depth], thickness: 0.03, Palette.oak, Textures.oak, every: Textures.oakSize, at: [0, -0.013, 0], rough: 0.55, in: root)

        for zone in zones.values where zone.kind.isWet {
            let isBath = zone.kind == .bath
            kit.floor([zone.rect.width, zone.rect.depth], isBath ? Palette.bathTile : Palette.toiletFloor, isBath ? Textures.bathTile : Textures.terrazzo,
                      every: isBath ? 1.5 : 1.3, at: zone.rect.center + [0, 0.001, 0], rough: isBath ? 0.3 : 0.6, in: root)
            let light = Entity()
            light.position = zone.rect.center + [0, 1.7, 0]
            root.addChild(light)
            shellLamps.append(Lamp(shade: nil, light: light, color: RGB(0xFFD9A8), intensity: 9000))
        }

        let t: Float = 0.1
        let north = wall(at: [0, 0, b.minZ - t / 2], normal: [0, 0, -1])
        let northFree = freeSpan(along: \.x, from: b.minX, to: b.maxX) { abs($0.minZ - b.minZ) < 0.06 }
        let northWindow = window(in: northFree, share: 0.36, widest: 1.5)
        build(north, along: [1, 0, 0], from: b.minX - t, to: b.maxX + t, hole: northWindow, sill: 1.18, head: 2.02, inside: (b.minX, b.maxX))
        if let window = northWindow { decorate(north, from: window.to, to: northFree.to) }

        let west = wall(at: [b.minX - t / 2, 0, 0], normal: [-1, 0, 0])
        let westFree = freeSpan(along: \.z, from: b.minZ, to: b.maxZ) { abs($0.minX - b.minX) < 0.06 }
        build(west, along: [0, 0, 1], from: b.minZ, to: b.maxZ + t, hole: window(in: westFree, share: 0.55, widest: 1.3), sill: 0.95, head: 2.02, inside: (b.minZ, b.maxZ))

        let east = wall(at: [b.maxX + t / 2, 0, 0], normal: [1, 0, 0])
        build(east, along: [0, 0, 1], from: b.minZ, to: b.maxZ + t, hole: nil, sill: 0, head: 0, inside: (b.minZ, b.maxZ), inward: -1)

        // 玄関の床の近くに扉を付ける
        let south = wall(at: [0, 0, b.maxZ + t / 2], normal: [0, 0, 1])
        let entrance = layout.items.first { $0.kind == .entrance && layout.depth - $0.z < 1.2 }
        if let entrance {
            let x = min(max(b.minX + entrance.x, b.minX + 0.6), b.maxX - 0.6)
            build(south, along: [1, 0, 0], from: b.minX, to: b.maxX, hole: (x - 0.45, x + 0.45), sill: 0, head: 2.0, isWindow: false, inside: (b.minX, b.maxX), inward: -1)
            door(on: south, at: x)
        } else {
            build(south, along: [1, 0, 0], from: b.minX, to: b.maxX, hole: nil, sill: 0, head: 0, inside: (b.minX, b.maxX), inward: -1)
        }

        // 水回りに面した壁は、部屋ごとの色の板を重ねる
        for zone in zones.values where zone.kind.isWet {
            let r = zone.rect, h = Self.wallHeight
            let color = zone.kind == .bath ? RGB(0xDDEFEC) : RGB(0xF7E2D7)
            if abs(r.minZ - b.minZ) < 0.06 { kit.box([r.width, h, 0.012], color, at: [r.center.x, h / 2, t / 2 + 0.004], r: 0.002, in: north) }
            if abs(r.minX - b.minX) < 0.06 { kit.box([0.012, h, r.depth], color, at: [t / 2 + 0.004, h / 2, r.center.z], r: 0.002, in: west) }
            if abs(r.maxX - b.maxX) < 0.06 { kit.box([0.012, h, r.depth], color, at: [-t / 2 - 0.004, h / 2, r.center.z], r: 0.002, in: east) }
            if abs(r.maxZ - b.maxZ) < 0.06 { kit.box([r.width, h, 0.012], color, at: [r.center.x, h / 2, -t / 2 - 0.004], r: 0.002, in: south) }
        }

        // 壁と床、壁と壁の境目を少し暗くする。壁が沈むと、床の帯も一緒に床下へ隠れる
        for (wall, length, angle) in [(north, b.width, Float(0)), (west, b.depth, .pi / 2), (east, b.depth, -.pi / 2), (south, b.width, .pi)] {
            let holder = Entity()
            holder.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
            if let strip = ContactShadow.strip(length: length, reach: 0.42, strength: 0.30) {
                strip.position.z += t / 2
                holder.addChild(strip)
            }
            wall.addChild(holder)
        }
        for (wall, corner, angle) in [(north, b.minX, Float(-1)), (west, b.minZ, 1)] {
            guard let strip = ContactShadow.strip(length: Self.wallHeight, reach: 0.5, strength: 0.16) else { continue }
            // 床の帯を起こして、角から壁に沿って薄れる向きに立てる
            let along: SIMD3<Float> = angle < 0 ? [1, 0, 0] : [0, 0, 1], out: SIMD3<Float> = angle < 0 ? [0, 0, 1] : [1, 0, 0]
            let up = simd_cross(out, along)
            strip.orientation = simd_quatf(simd_float3x3(up, out, along))
            strip.position = along * (corner + 0.5 / 2) + out * (t / 2 + 0.016) + [0, Self.wallHeight / 2, 0]
            wall.addChild(strip)
        }

        root.addChild(partitions)
        buildPartitions()
    }

    private func door(on wall: Entity, at x: Float) {
        kit.box([0.88, 1.98, 0.05], Palette.moss, at: [x, 0.99, 0], r: 0.008, rough: 0.5, in: wall)
        for (y, tall) in [(Float(1.42), Float(0.86)), (0.48, 0.62)] {
            kit.box([0.62, tall, 0.058], Palette.moss.mixed(Palette.white, 0.10), at: [x, y, 0], r: 0.012, rough: 0.5, in: wall)
        }
        kit.cylinder(0.026, 0.014, Palette.steel, at: [x + 0.36, 0.98, -0.032], r: 0.004, .metal, turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), in: wall)
        kit.form(.tube([[x + 0.36, 0.98, -0.03], [x + 0.36, 0.98, -0.07], [x + 0.25, 0.98, -0.075]], 0.011), Palette.steel, .metal, in: wall)
    }

    private func wall(at position: SIMD3<Float>, normal: SIMD3<Float>) -> Entity {
        let entity = Entity()
        entity.position = position
        root.addChild(entity)
        walls.append(Wall(entity: entity, normal: normal))
        return entity
    }

    /// 水回りに隠れていない壁のうち、いちばん長い区間
    private func freeSpan(
        along axis: KeyPath<SIMD3<Float>, Float>, from start: Float, to end: Float, touching: (FloorRect) -> Bool
    ) -> (from: Float, to: Float) {
        let blocked = zones.values.filter { $0.kind.isWet && touching($0.rect) }.map { zone in
            let low = SIMD3(zone.rect.minX, 0, zone.rect.minZ), high = SIMD3(zone.rect.maxX, 0, zone.rect.maxZ)
            return (from: low[keyPath: axis], to: high[keyPath: axis])
        }.sorted { $0.from < $1.from }
        var best = (from: start, to: start), cursor = start
        for span in blocked + [(from: end, to: end)] {
            if span.from - cursor > best.to - best.from { best = (cursor, span.from) }
            cursor = max(cursor, span.to)
        }
        return best
    }

    private func window(in span: (from: Float, to: Float), share: Float, widest: Float) -> (from: Float, to: Float)? {
        let length = span.to - span.from
        guard length > 1.3 else { return nil }
        let width = min(widest, length - 0.8), center = span.from + max(length * share, width / 2 + 0.35)
        let clamped = min(center, span.to - width / 2 - 0.35)
        return (clamped - width / 2, clamped + width / 2)
    }

    /// 開口のある壁。穴をあける代わりに、周りを4枚の板で囲む
    private func build(
        _ parent: Entity, along axis: SIMD3<Float>, from start: Float, to end: Float,
        hole: (from: Float, to: Float)?, sill: Float, head: Float, isWindow: Bool = true, inside: (from: Float, to: Float), inward: Float = 1
    ) {
        let h = Self.wallHeight, t: Float = 0.1
        let across = SIMD3<Float>(1, 1, 1) - axis - [0, 1, 0]
        func panel(_ from: Float, _ to: Float, _ y0: Float, _ y1: Float) {
            guard to - from > 0.01, y1 - y0 > 0.01 else { return }
            kit.box(axis * (to - from) + across * t + [0, y1 - y0, 0], Palette.plaster,
                    at: axis * ((from + to) / 2) + [0, (y0 + y1) / 2, 0], r: 0.004, in: parent)
        }
        // 巾木。扉の所だけ切る
        func board(_ from: Float, _ to: Float) {
            guard to - from > 0.02 else { return }
            kit.box(axis * (to - from) + across * 0.022 + [0, 0.07, 0], Palette.white, at: axis * ((from + to) / 2) + across * (inward * (t / 2 + 0.011)) + [0, 0.035, 0], r: 0.006, rough: 0.5, in: parent)
        }
        if let hole, !isWindow {
            board(inside.from, hole.from)
            board(hole.to, inside.to)
        } else { board(inside.from, inside.to) }
        guard let hole else { return panel(start, end, 0, h) }
        panel(start, hole.from, 0, h)
        panel(hole.to, end, 0, h)
        panel(hole.from, hole.to, 0, sill)
        panel(hole.from, hole.to, head, h)

        guard isWindow else { return }
        let width = hole.to - hole.from, center = (hole.from + hole.to) / 2, tall = head - sill, middle = (sill + head) / 2
        let bar: Float = 0.045
        for (offset, y, w, tallness) in [
            (Float(0), sill, width, bar), (0, head, width, bar), (0, middle, width, bar * 0.6),
            (-width / 2, middle, bar, tall), (width / 2, middle, bar, tall), (0, middle, bar * 0.6, tall),
        ] {
            kit.box(axis * w + across * (t + 0.035) + [0, tallness, 0], Palette.white, at: axis * (center + offset) + [0, y, 0], r: 0.008, rough: 0.5, in: parent)
        }
        kit.box(axis * (width + 0.14) + across * 0.2 + [0, 0.03, 0], Palette.oak, at: axis * center + [0, sill - 0.03, 0] + across * 0.05, r: 0.008, .wood, in: parent)
        // カーテン。棒に寄せたひだが、下へいくほどゆるむ
        let rod = head + 0.13, outer = width / 2 + 0.10
        kit.form(.tube([axis * (center - outer - 0.05) + across * 0.115 + [0, rod, 0], axis * (center + outer + 0.05) + across * 0.115 + [0, rod, 0]], 0.011, isSmooth: false), Palette.walnut, .wood, in: parent)
        for side in [Float(-1), 1] {
            kit.ball([0.042, 0.042, 0.042], Palette.walnut, at: axis * (center + side * (outer + 0.06)) + across * 0.115 + [0, rod, 0], in: parent)
            let drape = Sculpt.cloth(44, 8, thickness: 0.006, hem: 0.02) { u, v in
                let fall = 1 - v, spread = 0.23 + 0.045 * fall * fall
                let along: Float = side * (outer - u * spread), sway: Float = 0.6 * sin(fall * 2.2 + side)
                let fold: Float = sin(u * 2 * .pi * 4.5 + sway) * (0.020 + 0.010 * fall)
                let y: Float = sill - 0.10 + (rod + 0.02 - sill + 0.10) * v
                let flat: SIMD3<Float> = axis * (center + along) + across * (0.112 + fold)
                return flat + SIMD3<Float>(0, y, 0)
            }
            kit.form(drape, Palette.blush.mixed(Palette.white, 0.25), .fabric, in: parent)
        }
    }

    /// 窓の右に余裕があれば、額と時計を掛ける
    private func decorate(_ wall: Entity, from start: Float, to end: Float) {
        let upright = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        if end - start > 0.75 {
            let x = start + 0.40
            kit.box([0.36, 0.48, 0.022], Palette.oak, at: [x, 1.66, 0.061], r: 0.006, .wood, in: wall)
            kit.box([0.32, 0.44, 0.012], Palette.white, at: [x, 1.66, 0.070], r: 0.002, in: wall)
            // 丘と太陽
            kit.box([0.25, 0.37, 0.006], RGB(0xBFDDE0), at: [x, 1.66, 0.075], r: 0, in: wall)
            kit.cylinder(0.052, 0.005, Palette.marigold, at: [x + 0.045, 1.745, 0.080], turn: upright, in: wall)
            var hills = Path()
            hills.move(to: CGPoint(x: -0.125, y: -0.185))
            hills.addLine(to: CGPoint(x: -0.125, y: -0.02))
            hills.addCurve(to: CGPoint(x: 0.125, y: -0.06), control1: CGPoint(x: -0.03, y: 0.05), control2: CGPoint(x: 0.03, y: -0.13))
            hills.addLine(to: CGPoint(x: 0.125, y: -0.185))
            hills.closeSubpath()
            kit.add(kit.extrude(hills, depth: 0.006), Palette.teal, at: [x, 1.66, 0.081], in: wall)
        }
        if end - start > 1.2 {
            let x = min(start + 1.12, end - 0.28)
            kit.form(.lathe([[0, 0], [0.150, 0], [0.150, 0.026], [0.128, 0.030], [0.124, 0.016], [0, 0.016]], round: 0.007, around: 56), Palette.tomato, at: [x, 1.9, 0.052], rough: 0.4, turn: upright, in: wall)
            kit.cylinder(0.125, 0.008, Palette.white, at: [x, 1.9, 0.067], r: 0.002, turn: upright, in: wall)
            for i in 0..<12 {
                let mark = simd_quatf(angle: Float(i) * .pi / 6, axis: [0, 0, -1])
                kit.box([0.006, i.isMultiple(of: 3) ? 0.020 : 0.010, 0.004], Palette.ink, at: [x, 1.9, 0.072] + mark.act([0, 0.105, 0]), r: 0, turn: mark, in: wall)
            }
            kit.box([0.012, 0.085, 0.006], Palette.ink, at: [x, 1.935, 0.075], r: 0.002, in: wall)
            kit.box([0.060, 0.012, 0.006], Palette.ink, at: [x + 0.026, 1.9, 0.075], r: 0.002, in: wall)
            kit.cylinder(0.009, 0.010, Palette.tomato, at: [x, 1.9, 0.077], turn: upright, in: wall)
        }
    }

    /// 水回りを低い間仕切りで囲む。居室や廊下に面した辺に出入り口を1つあける
    private func buildPartitions() {
        struct Edge {
            let a: SIMD2<Float>, b: SIMD2<Float>, outside: SIMD2<Float>
            var length: Float { simd_distance(a, b) }
        }
        let b = bounds
        var built: [Edge] = []
        for kind in AreaKind.allCases where kind.isWet {
            guard let r = zones[kind]?.rect else { continue }
            let cx = r.center.x, cz = r.center.z, step: Float = 0.3
            var edges: [Edge] = []
            if abs(r.minZ - b.minZ) > 0.06 { edges.append(Edge(a: [r.minX, r.minZ], b: [r.maxX, r.minZ], outside: [cx, r.minZ - step])) }
            if abs(r.maxZ - b.maxZ) > 0.06 { edges.append(Edge(a: [r.minX, r.maxZ], b: [r.maxX, r.maxZ], outside: [cx, r.maxZ + step])) }
            if abs(r.minX - b.minX) > 0.06 { edges.append(Edge(a: [r.minX, r.minZ], b: [r.minX, r.maxZ], outside: [r.minX - step, cz])) }
            if abs(r.maxX - b.maxX) > 0.06 { edges.append(Edge(a: [r.maxX, r.minZ], b: [r.maxX, r.maxZ], outside: [r.maxX + step, cz])) }

            func score(_ edge: Edge) -> Float {
                guard let neighbor = zones.values.first(where: { $0.rect.contains(edge.outside.x, edge.outside.y) }) else { return 3 }
                return neighbor.kind.isWet ? 0 : 2
            }
            let door = edges.max { score($0) + $0.length * 0.05 < score($1) + $1.length * 0.05 }
            for edge in edges {
                // 隣の水回りがもう作った壁とは重ねない
                let isShared = built.contains { simd_distance(($0.a + $0.b) / 2, (edge.a + edge.b) / 2) < 0.5 && abs(simd_dot(simd_normalize($0.b - $0.a), simd_normalize(edge.b - edge.a))) > 0.9 && score(edge) == 0 }
                if isShared { continue }
                built.append(edge)
                if edge.a == door?.a, edge.b == door?.b, edge.length > 0.9 {
                    let gap = min(0.78, edge.length - 0.3) / edge.length, middle: Float = 0.62
                    let from = max(0.06, middle - gap / 2), to = min(0.96, middle + gap / 2)
                    partition(edge.a, simd_mix(edge.a, edge.b, SIMD2(repeating: from)))
                    partition(simd_mix(edge.a, edge.b, SIMD2(repeating: to)), edge.b)
                } else {
                    partition(edge.a, edge.b)
                }
            }
        }
    }

    private func partition(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
        let h = Self.fenceHeight, t: Float = 0.07
        let center = (a + b) / 2, delta = simd_abs(b - a)
        fences.append(FloorRect(minX: min(a.x, b.x) - t / 2, maxX: max(a.x, b.x) + t / 2, minZ: min(a.y, b.y) - t / 2, maxZ: max(a.y, b.y) + t / 2))
        kit.box([delta.x + t, h, delta.y + t], Palette.plaster, at: [center.x, h / 2, center.y], r: 0.008, in: partitions)
        // 上に木の笠木を載せ、壁と違う物だと分かるようにする
        kit.box([delta.x + t + 0.014, 0.022, delta.y + t + 0.014], Palette.oak, at: [center.x, h + 0.008, center.y], r: 0.007, .wood, in: partitions)
        if let model = ContactShadow.model(around: delta + SIMD2(repeating: t), reach: 0.20, strength: 0.30) {
            let shadow = ContactShadow.entity(model)
            shadow.position += [center.x, 0, center.y]
            partitions.addChild(shadow)
        }
    }

    private func buildNamePlate() {
        guard let mesh = kit.namePlate else { return }
        // 文字のメッシュはポイント換算の大きさで出てくるので、測ってから実寸に合わせる
        let scale = 0.15 / mesh.bounds.extents.y
        let center = mesh.bounds.center * scale
        for isSouth in [true, false] {
            let holder = Entity()
            holder.orientation = simd_quatf(angle: isSouth ? 0 : .pi / 2, axis: [0, 1, 0])
            holder.position = isSouth ? [0, -0.235, bounds.maxZ + 0.2] : [bounds.maxX + 0.2, -0.235, 0]
            root.addChild(holder)
            let plate = kit.add(mesh, Palette.stone, at: -center, rough: 0.7, in: holder)
            plate.scale = SIMD3(repeating: scale)
        }
    }

    // MARK: - 散らかり

    private func buildClutter(_ zone: ZoneModel) {
        func place(
            _ kind: ClutterKind, floor: SIMD2<Float>, on host: FurnitureKind? = nil, _ offset: SIMD2<Float> = .zero,
            over threshold: Float, turn: Float = 0, _ build: (Entity) -> Void
        ) {
            let clutter = Clutter(kind: kind, threshold: threshold, host: host.map { ($0, offset) }, floor: floor, turn: turn)
            clutter.entity.isEnabled = false
            root.addChild(clutter.entity)
            build(clutter.entity)
            zone.clutter.append(clutter)
        }

        switch zone.kind {
        case .desk:
            place(.mug, floor: [0.50, 0.55], on: .desk, [0.52, 0.07], over: 0.30, turn: 0.7) { mug(in: $0, Palette.tomato) }
            place(.paper, floor: [0.44, 0.74], on: .desk, [0.32, 0.20], over: 0.40) { paperBall(in: $0) }
            place(.pen, floor: [0.38, 0.80], on: .desk, [0.08, 0.25], over: 0.48, turn: 0.9) {
                kit.cylinder(0.008, 0.16, Palette.ink, at: [0, 0.008, 0], turn: simd_quatf(angle: .pi / 2, axis: [0, 0, 1]), in: $0)
            }
            place(.books, floor: [0.17, 0.62], on: .desk, [-0.60, 0.10], over: 0.56, turn: 0.3) {
                for (i, color) in [Palette.moss, Palette.marigold, Palette.denim].enumerated() {
                    kit.box([0.21, 0.032, 0.16], color, at: [Float(i) * 0.014, 0.016 + Float(i) * 0.033, 0], r: 0.004,
                            turn: simd_quatf(angle: Float(i) * 0.28, axis: [0, 1, 0]), in: $0)
                }
            }
            place(.cable, floor: [0.27, 0.78], on: .desk, [-0.40, 0.23], over: 0.64) { cable(in: $0) }
            place(.paper, floor: [0.66, 0.78], over: 0.72) { paperBall(in: $0) }
            place(.mug, floor: [0.22, 0.30], on: .desk, [-0.44, -0.10], over: 0.80, turn: 2.4) { mug(in: $0, Palette.white) }
        case .floor:
            place(.shirt, floor: [0.30, 0.52], over: 0.30, turn: 0.5) { shirt(in: $0, RGB(0xF7F3EA)) }
            place(.bag, floor: [0.72, 0.60], over: 0.42, turn: -0.5) { tote(in: $0) }
            place(.sock, floor: [0.42, 0.30], over: 0.50, turn: 1.2) { sock(in: $0) }
            place(.paper, floor: [0.17, 0.72], over: 0.58) { paperBall(in: $0) }
            place(.shirt, floor: [0.14, 0.40], over: 0.68, turn: 2.2) { shirt(in: $0, Palette.blush) }
            place(.sock, floor: [0.47, 0.86], over: 0.74, turn: -0.4) { sock(in: $0) }
        case .bed:
            place(.pajamas, floor: [0.44, 0.52], on: .bed, [0.42, 0.02], over: 0.30, turn: 0.3) {
                kit.form(FurnitureBuilder.heap([0.46, 0.12, 0.36], seed: 0.4), RGB(0xE8D7F0), at: [0, 0.055, 0], .fabric, in: $0)
                kit.form(FurnitureBuilder.heap([0.27, 0.11, 0.24], seed: 3.1), RGB(0xD9C3E6), at: [0.10, 0.125, 0.04], .fabric, in: $0)
            }
            place(.magazine, floor: [0.30, 0.66], on: .bed, [-0.04, 0.12], over: 0.42, turn: 0.5) {
                for side in [Float(-1), 1] {
                    kit.box([0.15, 0.012, 0.21], side < 0 ? Palette.white : Palette.blush, at: [side * 0.073, 0.018, 0], r: 0.003,
                            turn: simd_quatf(angle: side * 0.14, axis: [0, 0, 1]), in: $0)
                }
            }
            place(.pillow, floor: [0.64, 0.80], over: 0.52, turn: 0.9) {
                kit.form(FurnitureBuilder.pillow([0.38, 0.17, 0.30]), Palette.marigold, at: [0, 0.075, 0], .fabric, turn: simd_quatf(angle: 0.12, axis: [0, 0, 1]), in: $0)
            }
            place(.sock, floor: [0.82, 0.86], over: 0.62, turn: 0.4) { sock(in: $0) }
        case .kitchen:
            place(.dishes, floor: [0.24, 0.30], on: .kitchen, [-0.02, 0.05], over: 0.30, turn: 0.4) { dishes(in: $0) }
            place(.mug, floor: [0.30, 0.72], on: .kitchen, [-0.02, -0.15], over: 0.42, turn: 1.9) { mug(in: $0, Palette.marigold) }
            place(.bottle, floor: [0.22, 0.52], over: 0.52, turn: 0.7) { lyingBottle(in: $0, Palette.moss) }
            place(.towel, floor: [0.30, 0.84], over: 0.62, turn: 1.1) {
                kit.form(FurnitureBuilder.heap([0.32, 0.08, 0.24], seed: 2.6), Palette.tomato.mixed(Palette.white, 0.35), at: [0, 0.035, 0], .fabric, in: $0)
            }
            place(.paper, floor: [0.34, 0.16], over: 0.72) { paperBall(in: $0) }
        case .bath:
            place(.bottle, floor: [0.62, 0.36], over: 0.30, turn: 0.8) {
                lyingBottle(in: $0, Palette.teal)
            }
            place(.towel, floor: [0.62, 0.70], over: 0.44, turn: 0.4) {
                kit.form(FurnitureBuilder.heap([0.44, 0.10, 0.32], seed: 5.2), Palette.white, at: [0, 0.045, 0], .fabric, in: $0)
                kit.form(FurnitureBuilder.heap([0.25, 0.10, 0.22], seed: 1.9), RGB(0xE9E2D4), at: [-0.07, 0.105, 0.02], .fabric, in: $0)
            }
            place(.bottle, floor: [0.90, 0.56], over: 0.60, turn: 2.2) {
                lyingBottle(in: $0, Palette.blush)
            }
        case .toilet:
            place(.roll, floor: [0.66, 0.70], over: 0.30, turn: 0.5) { emptyRoll(in: $0) }
            place(.roll, floor: [0.76, 0.48], over: 0.46, turn: 1.7) { emptyRoll(in: $0) }
            place(.paper, floor: [0.56, 0.88], over: 0.58) { paperBall(in: $0) }
            place(.roll, floor: [0.86, 0.80], over: 0.70, turn: 2.6) { emptyRoll(in: $0) }
        }
    }

    private func mug(in parent: Entity, _ color: RGB) {
        kit.form(.lathe([[0, 0], [0.036, 0], [0.046, 0.020], [0.046, 0.095], [0.040, 0.095], [0.039, 0.020], [0, 0.016]], round: 0.006, around: 32), color, .ceramic, in: parent)
        kit.cylinder(0.0395, 0.004, RGB(0x5A3A26), at: [0, 0.080, 0], rough: 0.2, in: parent)
        kit.form(.tube([[0.043, 0.076, 0], [0.072, 0.078, 0], [0.080, 0.050, 0], [0.066, 0.026, 0], [0.043, 0.026, 0]], 0.0065), color, .ceramic, in: parent)
    }

    /// 重ねたままの皿と、その上の茶わん
    private func dishes(in parent: Entity) {
        for (i, color) in [Palette.white, RGB(0x9FD0D2), Palette.white].enumerated() {
            kit.form(.lathe([[0, 0], [0.050, 0], [0.092, 0.016], [0.088, 0.020], [0.048, 0.006], [0, 0.006]], round: 0.003, around: 40), color,
                     at: [Float(i % 2) * 0.008, Float(i) * 0.012, 0], .ceramic, in: parent)
        }
        kit.form(.lathe([[0, 0], [0.022, 0], [0.030, 0.012], [0.056, 0.050], [0.051, 0.050], [0.026, 0.014], [0, 0.012]], round: 0.004, around: 36), Palette.denim,
                 at: [0.012, 0.032, 0.006], .ceramic, turn: simd_quatf(angle: 0.12, axis: [0, 0, 1]), in: parent)
    }

    /// くしゃくしゃに丸めた紙。面をわざと角ばらせる
    private func paperBall(in parent: Entity) {
        kit.form(.pad([0.095, 0.088, 0.092], corner: 0.045, edge: 0.040, fine: true) { p in
            let crease = sin(p.x * 150 + p.y * 70) + sin(p.z * 130 - p.x * 60) + sin(p.y * 170 + p.z * 90)
            return p * (1 + 0.055 * (crease > 0 ? 1 : -1) + 0.03 * crease)
        }, Palette.white, at: [0, 0.042, 0], rough: 1, in: parent)
    }

    private func lyingBottle(in parent: Entity, _ color: RGB) {
        let lying = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])
        kit.form(.lathe([[0, 0], [0.034, 0], [0.037, 0.010], [0.037, 0.120], [0.014, 0.158], [0.014, 0.168], [0, 0.168]], round: 0.012, around: 28), color, at: [-0.085, 0.037, 0], rough: 0.35, turn: lying, in: parent)
        kit.cylinder(0.020, 0.030, Palette.white, at: [0.095, 0.037, 0], r: 0.004, rough: 0.4, turn: lying, in: parent)
    }

    private func cable(in parent: Entity) {
        var path = Path()
        path.move(to: CGPoint(x: -0.14, y: -0.03))
        path.addCurve(to: CGPoint(x: 0.13, y: 0.02), control1: CGPoint(x: 0.02, y: 0.18), control2: CGPoint(x: -0.06, y: -0.20))
        kit.slab(path.strokedPath(StrokeStyle(lineWidth: 0.012, lineCap: .round)), thickness: 0.010, Palette.white, at: [0, 0.008, 0], in: parent)
        kit.box([0.035, 0.018, 0.022], Palette.ink, at: [0.14, 0.01, -0.02], r: 0.004, in: parent)
    }

    private func shirt(in parent: Entity, _ color: RGB) {
        var path = Path()
        let points: [(CGFloat, CGFloat)] = [
            (-0.07, 0.20), (-0.17, 0.18), (-0.29, 0.06), (-0.21, -0.01), (-0.14, 0.05), (-0.15, -0.23),
            (0.15, -0.23), (0.14, 0.05), (0.21, -0.01), (0.29, 0.06), (0.17, 0.18), (0.07, 0.20),
        ]
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        path.addQuadCurve(to: CGPoint(x: -0.07, y: 0.20), control: CGPoint(x: 0, y: 0.12))
        path.closeSubpath()
        kit.slab(path, thickness: 0.030, color, at: [0, 0.022, 0], chamfer: 0.008, rough: 1, in: parent)
        kit.slab(Path(CGRect(x: -0.148, y: -0.10, width: 0.29, height: 0.04)), thickness: 0.004, Palette.tomato, at: [0, 0.039, 0], in: parent)
    }

    private func sock(in parent: Entity) {
        var path = Path()
        path.move(to: CGPoint(x: -0.03, y: 0.11))
        path.addLine(to: CGPoint(x: -0.03, y: -0.02))
        path.addQuadCurve(to: CGPoint(x: 0.10, y: -0.07), control: CGPoint(x: -0.02, y: -0.10))
        path.addQuadCurve(to: CGPoint(x: 0.03, y: 0.02), control: CGPoint(x: 0.12, y: -0.01))
        path.addLine(to: CGPoint(x: 0.03, y: 0.11))
        path.closeSubpath()
        kit.slab(path, thickness: 0.026, Palette.marigold, at: [0, 0.02, 0], chamfer: 0.007, rough: 1, in: parent)
    }

    private func tote(in parent: Entity) {
        kit.form(FurnitureBuilder.pillow([0.36, 0.15, 0.32], pinch: 0.04), Palette.ink.mixed(Palette.denim, 0.25), at: [0, 0.062, 0], .fabric, in: parent)
        for y in [Float(0.045), 0.085] {
            kit.form(.tube([[-0.085, y, -0.13], [-0.095, y, -0.23], [0, y - 0.02, -0.28], [0.095, y, -0.23], [0.085, y, -0.13]], 0.009), Palette.walnut, rough: 0.8, in: parent)
        }
    }

    private func emptyRoll(in parent: Entity) {
        kit.form(FurnitureBuilder.roll(radius: 0.024, core: 0.020, height: 0.11), RGB(0xC9A97F), at: [0, 0.024, 0], rough: 1, turn: simd_quatf(angle: .pi / 2, axis: [0, 0, 1]), in: parent)
    }
}
