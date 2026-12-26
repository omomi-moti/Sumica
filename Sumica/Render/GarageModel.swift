import Foundation
import RealityKit
import SwiftUI
import simd

/// 部屋の隣に建つガレージ。ごみの種類ごとに置き場があり、溜まった量だけ中身が増える。
/// 量やごみの日は知らない。毎フレーム `State` を受け取って、その見た目に近づける
final class GarageModel {
    struct State: Equatable {
        var fill: Float
        var isBagged: Bool
        /// もうすぐ出せる。小さく跳ねて知らせる
        var isDue: Bool
    }

    enum Moment {
        /// 袋を1つ積んだ
        case loaded(Int, at: SIMD3<Float>)
        /// 全部積み終わって走り出した
        case leaving(at: SIMD3<Float>)
        case finished
    }

    /// 1種類ぶんの置き場
    private final class Bin {
        let entity = Entity()
        let pieces: [TrashPiece]
        /// 出口に置く荷物
        let pack = Entity()
        /// 0 = 入れ物の中 / 1 = 出口
        var packed: Float = 0
        var presence: Float = 0
        var home: SIMD3<Float> = .zero
        var squash: Float = 0
        var squashVelocity: Float = 0
        var isLeaving = false
        /// 収集車へ積まれていく途中
        var load: Float = 0
        /// 出口での置き場所
        var slot: SIMD3<Float> = .zero
        var isNew = true

        init(_ kind: TrashKind, props: TrashProps) {
            pieces = props.container(kind, in: entity)
            props.pack(kind, in: pack)
        }
    }

    private struct Collection {
        var kinds: [TrashKind]
        var time: Float = 0
        var loadedAt: Float?
        var loaded = 0
        var hasLeft = false
    }

    static let width: Float = 4.0, back: Float = -1.9, front: Float = 1.0, roadEdge: Float = 2.4
    static let size = SIMD2<Float>(width + 0.4, roadEdge - back + 0.4)
    static let center = SIMD3<Float>(0, 0, (roadEdge + back) / 2)
    private static let road: Float = 1.72, exit: Float = 0.68, stop: Float = -0.85, away: Float = 3.1

    let root = Entity()
    private(set) var walls: [Wall] = []
    private(set) var lamps: [Lamp] = []
    var onMoment: (Moment) -> Void = { _ in }

    private let kit: Kit
    private let props: TrashProps
    private var bins: [TrashKind: Bin] = [:]
    private var order: [TrashKind] = []
    private let truck = Entity()
    private var wheels: [Entity] = []
    private var collection: Collection?
    private var time: Float = 0

    var isCollecting: Bool { collection != nil }

    init(kit: Kit) {
        self.kit = kit
        props = TrashProps(kit: kit)
        buildShell()
        wheels = props.truck(in: truck)
        truck.isEnabled = false
        root.addChild(truck)
    }

    // MARK: - 建物

    private func buildShell() {
        let w = Self.width, depth = Self.front - Self.back, z = (Self.front + Self.back) / 2
        let concrete = RGB(0xD5D2CB)
        kit.box([Self.size.x, 0.42, Self.size.y], Palette.slab, at: Self.center + [0, -0.235, 0], r: 0.1, in: root)
        kit.box([w, 0.03, depth], concrete, at: [0, -0.013, z], r: 0, rough: 0.7, texture: Textures.concrete, in: root)
        // 前の道。角を落とした台座から出ないように少し短くする
        let roadDepth = Self.roadEdge - Self.front - 0.12
        kit.box([w + 0.24, 0.012, roadDepth], RGB(0x5B6168), at: [0, -0.024, Self.front + 0.12 + roadDepth / 2], r: 0, rough: 1, in: root)
        for i in -2...2 { kit.box([0.44, 0.004, 0.05], Palette.white, at: [Float(i) * 0.84, -0.015, Self.roadEdge - 0.16], r: 0, in: root) }
        // 出口。まとめた袋を置く場所を、縞の線で囲む
        for i in 0..<16 {
            kit.box([0.13, 0.004, 0.10], i.isMultiple(of: 2) ? Palette.marigold : Palette.ink, at: [-1.875 + Float(i) * 0.25, 0.004, Self.front - 0.06], r: 0, in: root)
        }

        let t: Float = 0.1, h = RoomModel.wallHeight
        let north = wall(at: [0, 0, Self.back - t / 2], normal: [0, 0, -1])
        let west = wall(at: [-w / 2 - t / 2, 0, z], normal: [-1, 0, 0])
        let east = wall(at: [w / 2 + t / 2, 0, z], normal: [1, 0, 0])
        let upper = Palette.plaster, lower = RGB(0x5F8F8B)
        kit.box([w + t * 2, h, t], upper, at: [0, h / 2, 0], r: 0.004, in: north)
        kit.box([w, 0.92, 0.012], lower, at: [0, 0.46, t / 2 + 0.004], r: 0.002, in: north)
        for (side, wall) in [(Float(1), west), (-1, east)] {
            kit.box([t, h, depth], upper, at: [0, h / 2, 0], r: 0.004, in: wall)
            kit.box([0.012, 0.92, depth], lower, at: [side * (t / 2 + 0.004), 0.46, 0], r: 0.002, in: wall)
        }
        hangTools(on: north, at: 0.98)
        hangBike(on: west)
        hangLamp(on: north)
        shelf(on: north, at: -1.30)

        if let mesh = kit.garagePlate {
            let scale = 0.15 / mesh.bounds.extents.y
            for isFront in [true, false] {
                let holder = Entity()
                holder.orientation = simd_quatf(angle: isFront ? 0 : .pi / 2, axis: [0, 1, 0])
                holder.position = isFront ? [0, -0.235, Self.roadEdge + 0.2] : [w / 2 + 0.2, -0.235, Self.center.z]
                root.addChild(holder)
                kit.add(mesh, Palette.stone, at: -mesh.bounds.center * scale, rough: 0.7, in: holder).scale = SIMD3(repeating: scale)
            }
        }
    }

    private func wall(at position: SIMD3<Float>, normal: SIMD3<Float>) -> Entity {
        let entity = Entity()
        entity.position = position
        root.addChild(entity)
        walls.append(Wall(entity: entity, normal: normal))
        return entity
    }

    /// 穴あきの板と工具
    private func hangTools(on wall: Entity, at x: Float) {
        let z: Float = 0.075, steel = Palette.steel
        kit.box([1.35, 0.78, 0.03], Palette.oak, at: [x, 1.68, z - 0.01], r: 0.012, .wood, in: wall)
        for row in 0..<4 {
            for column in 0..<8 { kit.ball([0.016, 0.016, 0.008], Palette.walnut, at: [x - 0.58 + Float(column) * 0.166, 1.40 + Float(row) * 0.186, z + 0.007], in: wall) }
        }
        // かなづち
        kit.box([0.04, 0.42, 0.03], Palette.walnut, at: [x - 0.46, 1.66, z + 0.03], r: 0.01, in: wall)
        kit.box([0.20, 0.08, 0.06], RGB(0x4A5259), at: [x - 0.46, 1.87, z + 0.03], r: 0.012, rough: 0.35, in: wall)
        // スパナ
        kit.box([0.05, 0.38, 0.02], steel, at: [x - 0.16, 1.66, z + 0.025], r: 0.01, .metal, in: wall)
        for y: Float in [1.86, 1.47] { kit.ball([0.12, 0.11, 0.024], steel, at: [x - 0.16, y, z + 0.025], rough: 0.25, in: wall) }
        // のこぎり
        kit.box([0.46, 0.13, 0.014], steel, at: [x + 0.32, 1.74, z + 0.022], r: 0.004, rough: 0.25, turn: simd_quatf(angle: -0.5, axis: [0, 0, 1]), in: wall)
        kit.box([0.15, 0.17, 0.04], Palette.tomato, at: [x + 0.13, 1.85, z + 0.028], r: 0.03, rough: 0.5, turn: simd_quatf(angle: -0.5, axis: [0, 0, 1]), in: wall)
    }

    private func shelf(on wall: Entity, at x: Float) {
        kit.box([1.20, 0.04, 0.30], Palette.oak, at: [x, 1.42, 0.20], r: 0.01, .wood, in: wall)
        for side: Float in [-0.45, 0.45] { kit.box([0.03, 0.16, 0.22], Palette.ink, at: [x + side, 1.33, 0.16], r: 0.006, in: wall) }
        for (i, color) in [Palette.tomato, Palette.marigold, Palette.teal].enumerated() {
            let p = SIMD3(x - 0.44 + Float(i) * 0.21, 1.44, Float(0.20))
            kit.cylinder(0.085, 0.17, Palette.steel, at: p + [0, 0.085, 0], rough: 0.25, in: wall)
            kit.cylinder(0.087, 0.09, color, at: p + [0, 0.08, 0], rough: 0.6, in: wall)
        }
        kit.box([0.40, 0.19, 0.20], Palette.tomato, at: [x + 0.34, 1.535, 0.20], r: 0.02, rough: 0.4, in: wall)
        kit.box([0.20, 0.03, 0.03], Palette.ink, at: [x + 0.34, 1.67, 0.20], r: 0.01, in: wall)
    }

    /// 壁に掛けた自転車
    private func hangBike(on wall: Entity) {
        let bike = Entity()
        bike.position = [0.20, 1.34, -0.10]
        bike.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        wall.addChild(bike)
        let upright = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        for x: Float in [-0.48, 0.48] {
            kit.form(.torus(0.30, 0.020, around: 64), Palette.ink, at: [x, 0.30, 0], rough: 0.9, turn: upright, in: bike)
            kit.form(.torus(0.274, 0.008, around: 64), Palette.steel, at: [x, 0.30, 0], .metal, turn: upright, in: bike)
            kit.ball([0.05, 0.05, 0.06], Palette.steel, at: [x, 0.30, 0], rough: 0.3, in: bike)
            for i in 0..<4 {
                kit.box([0.56, 0.006, 0.006], Palette.steel, at: [x, 0.30, 0], r: 0, rough: 0.3, turn: simd_quatf(angle: Float(i) * .pi / 4, axis: [0, 0, 1]), in: bike)
            }
        }
        func tube(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ color: RGB = Palette.marigold, _ radius: Float = 0.018) {
            let d = b - a
            kit.cylinder(radius, simd_length(d), color, at: [(a.x + b.x) / 2, (a.y + b.y) / 2, 0], rough: 0.35, turn: simd_quatf(angle: atan2(-d.x, d.y), axis: [0, 0, 1]), in: bike)
        }
        let rear = SIMD2<Float>(-0.48, 0.30), crank = SIMD2<Float>(-0.08, 0.27), seat = SIMD2<Float>(-0.20, 0.66), head = SIMD2<Float>(0.34, 0.66), hub = SIMD2<Float>(0.48, 0.30)
        for (a, b) in [(rear, crank), (rear, seat), (crank, seat), (seat, head), (crank, head), (head, hub)] { tube(a, b) }
        tube(seat, seat + [-0.02, 0.10], Palette.steel, 0.012)
        tube(head, head + [-0.03, 0.14], Palette.steel, 0.012)
        kit.ball([0.22, 0.05, 0.10], Palette.ink, at: [seat.x - 0.02, seat.y + 0.11, 0], in: bike)
        kit.cylinder(0.014, 0.40, Palette.ink, at: [head.x - 0.03, head.y + 0.14, 0], turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), in: bike)
        kit.cylinder(0.07, 0.02, Palette.steel, at: [crank.x, crank.y, 0.02], rough: 0.3, turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), in: bike)
    }

    private func hangLamp(on wall: Entity) {
        let x: Float = -0.12
        kit.box([0.03, 0.03, 0.50], Palette.ink, at: [x, 2.22, 0.28], r: 0.008, in: wall)
        kit.form(.lathe([[0, 0.10], [0.035, 0.10], [0.205, 0.004], [0.215, 0], [0.205, 0.030], [0.060, 0.125], [0.045, 0.19], [0, 0.20]], round: 0.014, around: 56), Palette.tomato, at: [x, 2.00, 0.50], rough: 0.45, in: wall)
        let shade = kit.ball([0.12, 0.08, 0.12], RGB(0xFFF1CF), at: [x, 1.99, 0.50], in: wall)
        let light = Entity()
        light.position = [x, 1.75, Self.back + 0.95]
        root.addChild(light)
        lamps.append(Lamp(shade: shade, light: light, color: RGB(0xFFD9A0), intensity: 30_000))
    }

    // MARK: - 置き場

    /// 使う種類が増減したら、並べ直す
    func arrange(_ kinds: [TrashKind]) {
        guard kinds != order else { return }
        order = kinds
        for (kind, bin) in bins where !kinds.contains(kind) {
            bin.entity.removeFromParent()
            bin.pack.removeFromParent()
            bins[kind] = nil
        }
        let spots = Self.spots(kinds.count)
        for (i, kind) in kinds.enumerated() {
            let bin = bins[kind] ?? makeBin(kind)
            bin.home = spots[i]
        }
    }

    /// 置き場を1種類だけ先に作っておく。全部をまとめて作ると、ガレージへ移る瞬間に引っかかる
    func prepare(_ kinds: [TrashKind]) {
        if let kind = kinds.first(where: { bins[$0] == nil }) { _ = makeBin(kind) }
    }

    private func makeBin(_ kind: TrashKind) -> Bin {
        let bin = Bin(kind, props: props)
        let outline = Kit.roundedRect(1.06, 0.94, 0.08).strokedPath(StrokeStyle(lineWidth: 0.045))
        kit.slab(outline, thickness: 0.004, kind.color, at: [0, 0.005, 0.03], in: bin.entity)
        root.addChild(bin.entity)
        root.addChild(bin.pack)
        bins[kind] = bin
        return bin
    }

    private static func spots(_ count: Int) -> [SIMD3<Float>] {
        let rows: [[Float]] = switch count {
        case 0: []
        case 1: [[0]]
        case 2: [[-0.72, 0.72]]
        case 3: [[-1.26, 0, 1.26]]
        case 4: [[-0.72, 0.72], [-0.72, 0.72]]
        default: [[-1.26, 0, 1.26], [-0.66, 0.66]]
        }
        return rows.enumerated().flatMap { index, row in row.map { SIMD3($0, 0, rows.count == 1 ? -0.85 : (index == 0 ? -1.42 : -0.42)) } }
    }

    /// 名札を置く位置。奥の列は壁の側、手前の列は床に出して、ほかの置き場を隠さない
    func labelPoint(of kind: TrashKind) -> SIMD3<Float>? {
        bins[kind].map { $0.entity.position + ($0.home.z < -1 ? [0, 1.22, 0] : [0, 0.02, 0.50]) }
    }
    func home(of kind: TrashKind) -> SIMD3<Float>? { bins[kind]?.home }

    /// 指の先にある置き場
    func bin(alongRay origin: SIMD3<Float>, _ direction: SIMD3<Float>) -> TrashKind? {
        let origin = origin - root.position
        var best: (kind: TrashKind, distance: Float)?
        for (kind, bin) in bins {
            let a = (bin.home + [-0.55, 0, -0.45] - origin) / direction, b = (bin.home + [0.55, 0.95, 0.55] - origin) / direction
            let near = simd_reduce_max(simd_min(a, b)), far = simd_reduce_min(simd_max(a, b))
            if near <= far, far > 0, near < best?.distance ?? .infinity { best = (kind, near) }
        }
        return best?.kind
    }

    func poke(_ kind: TrashKind) { bins[kind]?.squashVelocity = -4 }

    // MARK: - 動き

    /// 収集車を呼ぶ。まだまとめていない物は、その場でまとめてから出す
    func collect(_ kinds: [TrashKind]) {
        let kinds = kinds.filter { bins[$0] != nil }
        guard collection == nil, !kinds.isEmpty else { return onMoment(.finished) }
        for kind in kinds {
            bins[kind]?.isLeaving = true
            bins[kind]?.load = 0
        }
        collection = Collection(kinds: kinds)
    }

    func tick(_ dt: Float, states: [TrashKind: State], isCalm: Bool) {
        time += dt
        var out = 0
        for (index, kind) in order.enumerated() {
            guard let bin = bins[kind], let state = states[kind] else { continue }
            // 右端から詰めて並べる。止まった収集車の陰に入らない
            if state.isBagged || bin.isLeaving {
                let slot = SIMD3(1.55 - Float(out) * 0.64, 0, Self.exit)
                bin.slot = bin.packed < 0.01 || bin.isNew ? slot : simd_mix(bin.slot, slot, SIMD3(repeating: 1 - exp(-dt * 9)))
                out += 1
            }
            tick(bin, state, dt, isCalm: isCalm, phase: Float(index))
        }
        tickCollection(dt, isCalm: isCalm)
    }

    private func tick(_ bin: Bin, _ state: State, _ dt: Float, isCalm: Bool, phase: Float) {
        let isFirst = bin.isNew
        bin.isNew = false
        bin.presence = isFirst ? 1 : min(1, bin.presence + dt * 3)
        for piece in bin.pieces { piece.tick(dt, fill: state.fill, snap: isFirst || isCalm) }
        bin.entity.position = isFirst ? bin.home : simd_mix(bin.entity.position, bin.home, SIMD3(repeating: 1 - exp(-dt * 9)))

        // 出す日が近いと、数秒おきに小さく跳ねる
        if state.isDue, !isCalm, !isCollecting, bin.squash.magnitude < 0.01, sin(time * 1.5 + phase * 1.1) > 0.9995 { bin.squashVelocity = -2.6 }
        bin.squashVelocity += (-bin.squash * 190 - bin.squashVelocity * 11) * dt
        bin.squash += bin.squashVelocity * dt
        bin.entity.scale = [1 - bin.squash * 0.5, 1 + bin.squash, 1 - bin.squash * 0.5]

        // まとめた荷物は、弧を描いて出口へ跳ぶ
        let isOut = state.isBagged || bin.isLeaving
        if isFirst || isCalm { bin.packed = isOut ? 1 : 0 } else { bin.packed = Ease.clamp(bin.packed + (isOut ? dt : -dt) / 0.62) }
        bin.pack.isEnabled = bin.packed > 0.001 && bin.load < 1
        guard bin.pack.isEnabled else { return }
        let t = Ease.inOut(bin.packed)
        var p = simd_mix(bin.home + [0, 0.25, 0], bin.slot, SIMD3(repeating: t))
        p.y += sin(t * .pi) * 0.85
        var scale = Ease.outBack(Ease.clamp(bin.packed / 0.35), 1.4)
        if bin.load > 0 {
            let hopper = truck.position + [1.02, 0.55, 0], u = Ease.inOut(bin.load)
            p = simd_mix(bin.slot, isCalm ? bin.slot : hopper, SIMD3(repeating: u))
            p.y += isCalm ? 0 : sin(u * .pi) * 0.75
            scale = 1 - 0.55 * u * u
        }
        bin.pack.position = p
        bin.pack.scale = SIMD3(repeating: max(0.02, scale))
        bin.pack.orientation = simd_quatf(angle: bin.load * 3 + phase * 0.7, axis: [0, 1, 0])
    }

    private static let arrive: Float = 1.5, each: Float = 0.34, hop: Float = 0.46, leave: Float = 1.5

    private func tickCollection(_ dt: Float, isCalm: Bool) {
        guard var run = collection else { return }
        run.time += dt
        let arrival = isCalm ? 0.1 : Self.arrive
        truck.isEnabled = !isCalm

        // 止まり、まとめ終わるのを待ってから積む
        if run.loadedAt == nil, run.time >= arrival, run.kinds.allSatisfy({ bins[$0]?.packed ?? 1 >= 1 }) { run.loadedAt = run.time }
        var x = Self.stop + (Self.away - Self.stop) * (1 - Ease.outCubic(run.time / arrival))
        if let start = run.loadedAt {
            for (i, kind) in run.kinds.enumerated() {
                bins[kind]?.load = Ease.clamp((run.time - start - Float(i) * Self.each) / Self.hop)
                if i == run.loaded, bins[kind]?.load ?? 1 >= 1 {
                    run.loaded += 1
                    onMoment(.loaded(i, at: root.position + truck.position + [1.0, 0.8, 0]))
                }
            }
            let end = start + Float(run.kinds.count - 1) * Self.each + Self.hop + 0.28
            if run.time > end {
                if !run.hasLeft {
                    run.hasLeft = true
                    onMoment(.leaving(at: root.position + [0, 0.55, Self.exit]))
                }
                let t = Ease.clamp((run.time - end) / (isCalm ? 0.4 : Self.leave))
                x = Self.stop - (Self.away + Self.stop) * t * t
                if t >= 1 {
                    for kind in run.kinds {
                        bins[kind]?.isLeaving = false
                        bins[kind]?.load = 0
                        bins[kind]?.packed = 0
                        bins[kind]?.pack.isEnabled = false
                    }
                    collection = nil
                    truck.isEnabled = false
                    return onMoment(.finished)
                }
            }
        }
        // 台座の端で消えたり現れたりする
        let edge = Ease.smooth(Self.away, Self.away - 1.1, abs(x))
        let bounce = abs(sin(run.time * 9)) * 0.018
        for wheel in wheels { wheel.orientation = simd_quatf(angle: x / 0.19, axis: [0, 0, -1]) }
        truck.position = [x, -0.02 + bounce, Self.road]
        truck.scale = SIMD3(repeating: max(0.02, edge))
        collection = run
    }
}
