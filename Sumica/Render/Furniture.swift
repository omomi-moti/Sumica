import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

extension AreaKind {
    /// 主な家具の高さ（メートル）。家具の形とタップ判定に使う
    var height: Float {
        switch self {
        case .desk: 0.84
        case .floor: 0.06
        case .bed: 0.54
        case .kitchen: 0.86
        case .bath, .toilet: 0.66
        }
    }
}

extension Palette {
    /// 家具に塗れる色。番号で保存するので、足すのは末尾だけ
    static let swatches: [RGB] = [tomato, marigold, teal, denim, blush, moss, white, oak, walnut, RGB(0x9FD0D2), ink]
}

/// 置かれた家具1つ
final class Furniture {
    private(set) var id: UUID
    let kind: FurnitureKind
    let swatch: Int?
    let entity = Entity()
    var parts: [Part] = []
    /// 床に落とすやわらかい影。跳ねても床に残す
    var contact: ModelEntity?
    /// 部品の実際の形。家具を動かしても変わらないので、一度だけ求める
    private(set) lazy var solids = parts.map { Solid($0, in: entity) }
    /// 上に物や埃が乗る面。家具の向きに沿った座標で持つ
    var surfaces: [Surface] = []
    var lamps: [Lamp] = []
    /// いま立っている区画。どこにも入っていなければ nil
    var zone: AreaKind?
    /// 床の上の定位置
    var home: SIMD3<Float> = .zero
    /// 向き。表示上の回転はここへ滑らかに追いつく
    var facing = simd_quatf(angle: 0, axis: [0, 1, 0])
    /// 床から浮いている高さ
    var lift: Float = 0
    var liftVelocity: Float = 0
    /// 綺麗になった瞬間の光り。1から0へ消える
    var flash: Float = 0
    /// 埃が取れている
    var isClean = false

    init(_ item: RoomLayout.Item) {
        id = item.id
        kind = item.kind
        swatch = item.swatch
    }

    /// 同じ見た目の家具として使い回す
    func adopt(_ item: RoomLayout.Item) { id = item.id }

    /// 部屋の座標を、家具の向きに沿った座標へ直す
    func local(_ x: Float, _ z: Float) -> SIMD2<Float> {
        let p = facing.inverse.act([x - home.x, 0, z - home.z])
        return [p.x, p.z]
    }

    /// 家具が浮いている間は、影だけを床へ戻す
    func groundContact() {
        guard let contact else { return }
        let y = (ContactShadow.height - entity.position.y) / max(entity.scale.y, 0.01)
        if abs(contact.position.y - y) > 0.0005 { contact.position.y = y }
    }
}

/// 夜になると点く灯り。`light` は光の出る場所。まわりを照らすのは `LampLight`
final class Lamp {
    let shade: ModelEntity?
    let light: Entity
    let color: RGB
    let intensity: Float
    /// 家具の灯りなら、傘の部品
    var part: Part?
    /// 傘に反映済みの明るさ
    private var shown: Float = -1

    init(shade: ModelEntity?, light: Entity, color: RGB, intensity: Float) {
        (self.shade, self.light, self.color, self.intensity) = (shade, light, color, intensity)
    }

    /// 傘を光らせる。材質の書き換えは重いので、明るさが変わったときだけにする
    func glow(_ level: Float) {
        if let part { return part.light(color, level) }
        guard shown != level, let shade, var material = shade.model?.materials.first as? PhysicallyBasedMaterial else { return }
        shown = level
        material.emissiveColor = .init(color: color.uiColor)
        material.emissiveIntensity = level * 1.6
        shade.model?.materials = [material]
    }
}

/// 家具を部品から組み立てる。正面は +z、原点は床の中心
struct FurnitureBuilder {
    let kit: Kit

    func make(_ item: RoomLayout.Item) -> Furniture {
        let f = Furniture(item)
        let index = item.swatch ?? item.kind.defaultSwatch ?? 6
        let accent = Palette.swatches[min(max(index, 0), Palette.swatches.count - 1)]
        f.parts = kit.collect { build(f, accent) }
        for lamp in f.lamps { lamp.part = f.parts.first { $0.entity === lamp.shade } }
        f.contact = kit.contactShadow(under: f)
        if let contact = f.contact { f.entity.addChild(contact) }
        return f
    }

    func surface(_ f: Furniture, _ x: Float = 0, _ z: Float = 0, w: Float, d: Float, y: Float) {
        f.surfaces.append(Surface(minX: x - w / 2, maxX: x + w / 2, minZ: z - d / 2, maxZ: z + d / 2, y: y))
    }

    func lamp(_ f: Furniture, _ shade: ModelEntity?, at position: SIMD3<Float>, color: RGB, intensity: Float) {
        let light = Entity()
        light.position = position
        f.entity.addChild(light)
        f.lamps.append(Lamp(shade: shade, light: light, color: color, intensity: intensity))
    }

    func turn(_ angle: Float, _ axis: SIMD3<Float>) -> simd_quatf { simd_quatf(angle: angle, axis: axis) }

    private func build(_ f: Furniture, _ accent: RGB) {
        switch f.kind {
        case .desk: desk(f, accent)
        case .chair: chair(f, accent)
        case .bookshelf: bookshelf(f, accent)
        case .sofa: sofa(f, accent)
        case .lowTable: lowTable(f, accent)
        case .beanbag: beanbag(f, accent)
        case .tvStand: tvStand(f, accent)
        case .floorLamp: floorLamp(f, accent)
        case .bed: bed(f, accent)
        case .sideTable: sideTable(f)
        case .clothesRack: clothesRack(f, accent)
        case .basket: basket(f, accent)
        case .rug: rug(f, accent)
        case .roundRug: roundRug(f, accent)
        case .runner: runner(f, accent)
        case .mat: bathMat(f, accent)
        case .plant: kit.plant(height: 1.05, leaves: 15, pot: accent, seed: "floor", in: f.entity, at: .zero)
        case .tub: tub(f, accent)
        case .bathStool: bathStool(f, accent)
        case .bucket: bucket(f, accent)
        case .bathRack: bathRack(f)
        case .washer: washer(f, accent)
        case .toilet: toilet(f)
        case .basin: basin(f)
        case .rolls: rolls(f)
        case .trashBin: trashBin(f, accent)
        case .kitchen: kitchen(f, accent)
        case .fridge: fridge(f, accent)
        case .entrance:
            kit.floor([1.60, 1.10], Palette.stone, Textures.entranceTile, every: 1.2, at: [0, 0.002, 0], rough: 0.8, in: f.entity)
            lamp(f, nil, at: [0, 1.7, 0], color: RGB(0xFFD9A8), intensity: 7000)
        case .shoeCabinet: shoeCabinet(f, accent)
        case .shoes: shoes(f, accent)
        case .writingDesk: writingDesk(f, accent)
        case .standingDesk: standingDesk(f, accent)
        case .woodChair: woodChair(f, accent)
        case .gamingChair: gamingChair(f, accent)
        case .stool: stool(f, accent)
        case .cubeShelf: cubeShelf(f, accent)
        case .ladderShelf: ladderShelf(f, accent)
        case .couchSofa: couchSofa(f, accent)
        case .armchair: armchair(f, accent)
        case .lowSofa: lowSofa(f, accent)
        case .kotatsu: kotatsu(f, accent)
        case .squareTable: squareTable(f, accent)
        case .floorCushion: floorCushion(f, accent)
        case .pouf: pouf(f, accent)
        case .tvBoard: tvBoard(f, accent)
        case .wallTV: wallTV(f, accent)
        case .arcLamp: arcLamp(f, accent)
        case .paperLamp: paperLamp(f)
        case .tripodLamp: tripodLamp(f, accent)
        case .futon: futon(f, accent)
        case .storageBed: storageBed(f, accent)
        case .pipeBed: pipeBed(f, accent)
        case .nightstand: nightstand(f, accent)
        case .cTable: cTable(f, accent)
        case .chest: chest(f, accent)
        case .wardrobe: wardrobe(f, accent)
        case .checkRug: checkRug(f, accent)
        case .tatamiRug: tatamiRug(f)
        case .furRug: furRug(f, accent)
        case .umbellata: umbellata(f, accent)
        case .sansevieria: sansevieria(f, accent)
        case .cactus: cactus(f, accent)
        case .gamingDesk: gamingDesk(f, accent)
        case .shellChair: shellChair(f, accent)
        case .rockingChair: rockingChair(f, accent)
        case .steelRack: steelRack(f, accent)
        case .cupboard: cupboard(f, accent)
        case .leatherSofa: leatherSofa(f, accent)
        case .ovalTable: ovalTable(f, accent)
        case .nestTable: nestTable(f, accent)
        case .longCushion: longCushion(f, accent)
        case .globeLamp: globeLamp(f)
        case .slatBed: slatBed(f, accent)
        case .doubleBed: doubleBed(f, accent)
        case .trayTable: trayTable(f, accent)
        case .drawerCase: drawerCase(f, accent)
        case .mirrorRack: mirrorRack(f, accent)
        case .laundryWagon: laundryWagon(f, accent)
        case .stripeRug: stripeRug(f, accent)
        case .flowerRug: flowerRug(f, accent)
        case .stoneMat: stoneMat(f)
        case .monstera: monstera(f, accent)
        case .clawTub: clawTub(f, accent)
        case .hinokiStool: hinokiStool(f)
        case .hinokiPail: hinokiPail(f)
        case .topWasher: topWasher(f, accent)
        case .pedalBin: pedalBin(f, accent)
        case .bigFridge: bigFridge(f, accent)
        case .tallShoeCabinet: tallShoeCabinet(f, accent)
        case .shoeRack: shoeRack(f, accent)
        case .shoeBench: shoeBench(f, accent)
        case .rainBoots: rainBoots(f, accent)
        }
    }

    // MARK: - 部屋

    private func desk(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        let top = AreaKind.desk.height * 0.88
        kit.box([1.7, 0.045, 0.64], accent, at: [0, top, 0], r: 0.014, .wood, in: e)
        // 天板へ向かって太くなる脚
        for x in [Float(-0.78), 0.78] {
            for z in [Float(-0.25), 0.25] {
                kit.form(.tube([[x * 1.012, 0.014, z * 1.06], [x, top - 0.02, z]], 0.014, end: 0.022, isSmooth: false), Palette.white, rough: 0.4, in: e)
            }
        }
        kit.box([0.38, 0.5, 0.5], Palette.white, at: [0.53, 0.3, 0], r: 0.018, in: e)
        for y in [Float(0.135), 0.29, 0.445] {
            kit.box([0.345, 0.142, 0.016], Palette.white, at: [0.53, y, 0.254], r: 0.007, in: e)
            kit.box([0.12, 0.016, 0.022], accent, at: [0.53, y + 0.035, 0.268], r: 0.007, .wood, in: e)
        }
        surface(f, w: 1.6, d: 0.58, y: top + 0.024)

        let y = top + 0.023
        kit.box([0.74, 0.43, 0.026], Palette.ink, at: [-0.05, y + 0.32, -0.17], r: 0.012, rough: 0.4, in: e)
        let screen = kit.box([0.70, 0.39, 0.004], RGB(0x5E7F95), at: [-0.05, y + 0.32, -0.156], r: 0.001, rough: 0.25, in: e)
        lamp(f, screen, at: [-0.05, y + 0.32, 0.1], color: RGB(0x9CC8E8), intensity: 500)
        kit.form(.tube([[-0.05, y + 0.01, -0.21], [-0.05, y + 0.14, -0.215], [-0.05, y + 0.24, -0.19]], 0.016), Palette.steel, .metal, in: e)
        kit.form(.pad([0.24, 0.012, 0.16], corner: 0.05, edge: 0.005), Palette.steel, at: [-0.05, y + 0.006, -0.18], .metal, in: e)
        keyboard(at: [-0.07, y, 0.12], in: e)
        kit.form(.pad([0.058, 0.028, 0.095], corner: 0.028, edge: 0.018, crown: 0.006), Palette.white, at: [0.24, y + 0.014, 0.12], rough: 0.5, in: e)
        kit.form(vessel(radius: 0.038, height: 0.09, wall: 0.005), Palette.teal, at: [0.42, y, -0.18], .ceramic, in: e)
        for (i, color) in [Palette.tomato, Palette.marigold, Palette.ink].enumerated() {
            kit.cylinder(0.006, 0.15, color, at: [0.41 + Float(i) * 0.012, y + 0.085, -0.18], turn: turn(Float(i - 1) * 0.2, [0, 0, 1]), in: e)
        }
        // 首の曲がったスタンド
        kit.form(.lathe([[0, 0], [0.072, 0], [0.070, 0.014], [0.014, 0.026], [0, 0.026]], round: 0.008), Palette.marigold, at: [-0.68, y, -0.16], rough: 0.4, in: e)
        kit.form(.tube([[-0.68, y + 0.02, -0.16], [-0.695, y + 0.24, -0.165], [-0.65, y + 0.45, -0.145], [-0.55, y + 0.505, -0.12], [-0.49, y + 0.46, -0.11]], 0.008), Palette.marigold, rough: 0.4, in: e)
        kit.form(shade(top: 0.028, bottom: 0.105, height: 0.12), Palette.marigold, at: [-0.49, y + 0.37, -0.11], rough: 0.4, in: e)
        let bulb = kit.ball([0.085, 0.06, 0.085], Palette.white, at: [-0.49, y + 0.385, -0.11], in: e)
        lamp(f, bulb, at: [-0.49, y + 0.33, -0.08], color: RGB(0xFFC988), intensity: 9000)
    }

    func keyboard(at p: SIMD3<Float>, in e: Entity) {
        kit.form(.pad([0.40, 0.016, 0.135], corner: 0.014, edge: 0.005), RGB(0xE6E3DC), at: p + [0, 0.008, 0], rough: 0.6, in: e)
        for row in 0..<4 { kit.box([0.375, 0.008, 0.024], Palette.white, at: p + [0, 0.018, -0.045 + Float(row) * 0.030], r: 0.0035, rough: 0.6, in: e) }
    }

    /// 上が開いた器。底から外側を上り、口を越えて内側へ下りる
    func vessel(radius: Float, height: Float, wall: Float, base: Float? = nil, round: Float = 0.006, around: Int = 32) -> Sculpt {
        let foot = base ?? radius
        return .lathe([
            [0, 0], [foot, 0], [radius, height], [radius - wall, height], [foot - wall, max(wall, height * 0.12)], [0, max(wall, height * 0.12)],
        ], round: round, around: around)
    }

    /// 下が開いた傘。裏側まで続く
    func shade(top: Float, bottom: Float, height: Float, wall: Float = 0.004) -> Sculpt {
        .lathe([[0, height - wall], [top - wall, height - wall], [bottom - wall, 0], [bottom, 0], [top, height], [0, height + top * 0.12]], round: 0.003, around: 40)
    }

    /// 四隅がとがり、真ん中がふくらんだクッション
    static func pillow(_ size: SIMD3<Float>, pinch: Float = 0.09) -> Sculpt {
        let half = SIMD2(size.x, size.z) / 2
        return .pad([size.x, size.y, size.z], corner: 0.035, edge: 0.03, crown: size.y * 0.18, fine: true) { p in
            let n = simd_clamp(SIMD2(p.x, p.z) / half, [-1, -1], [1, 1])
            let puff = ((1 - n.x * n.x * n.x * n.x) * (1 - n.y * n.y * n.y * n.y)).squareRoot()
            return [p.x * (1 - pinch * (1 - n.y * n.y)), p.y * (0.24 + 0.76 * puff), p.z * (1 - pinch * (1 - n.x * n.x))]
        }
    }

    /// 脱いだり丸めたりした布の山
    static func heap(_ size: SIMD3<Float>, seed: Float) -> Sculpt {
        .pad(size, corner: min(size.x, size.z) * 0.49, edge: min(size.x, size.z) * 0.36, crown: size.y * 0.25, fine: true) { p in
            let angle = atan2(p.z, p.x), out = simd_length(SIMD2(p.x / size.x, p.z / size.z)) * 2
            let wide: Float = sin(angle * 5 + seed + out * 3) * 0.5, narrow: Float = sin(angle * 9 - seed * 2) * 0.3
            let fine: Float = sin(p.x * 30 + p.z * 22 + seed) * 0.35
            let fold: Float = wide + narrow + fine
            let high: Float = max(0, p.y + size.y * 0.3) / size.y
            let swell: Float = 1 + fold * 0.07, rise: Float = fold * size.y * 0.13 * high
            return p * SIMD3<Float>(swell, 1, swell) + SIMD3<Float>(0, rise, 0)
        }
    }

    private func chair(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        // 前が少し下がった座面
        kit.form(.pad([0.47, 0.085, 0.45], corner: 0.13, edge: 0.035, crown: 0.014, fine: true) { p in
            [p.x, p.y - 0.35 * max(0, -p.z - 0.10) * max(0, -p.z - 0.10) * 4 + 0.10 * p.x * p.x, p.z]
        }, accent, at: [0, 0.47, 0], .fabric, in: e)
        // 背中を包む背もたれ
        kit.form(.pad([0.43, 0.065, 0.42], corner: 0.12, edge: 0.03, crown: 0.010, fine: true) { p in
            [p.x, p.y + 1.1 * p.x * p.x - 0.5 * (p.z + 0.06) * (p.z + 0.06), p.z]
        }, accent, at: [0, 0.83, 0.205], .fabric, turn: turn(0.12, [1, 0, 0]) * turn(-.pi / 2, [1, 0, 0]), in: e)
        kit.form(.tube([[0, 0.43, 0.06], [0, 0.45, 0.20], [0, 0.56, 0.262], [0, 0.76, 0.262]], 0.016), Palette.steel, .metal, in: e)
        casters(in: e)
    }

    /// 5本に分かれた、キャスターつきの脚
    func casters(in e: Entity) {
        kit.cylinder(0.024, 0.30, Palette.steel, at: [0, 0.29, 0], .metal, in: e)
        kit.cylinder(0.034, 0.10, Palette.ink, at: [0, 0.16, 0], rough: 0.5, in: e)
        let around = (0..<5).map { turn(Float($0) * 2 * .pi / 5, [0, 1, 0]) }
        let leg = Sculpt.tube([[0.01, 0.105, 0], [0.12, 0.095, 0], [0.235, 0.062, 0]], 0.021, end: 0.012)
        let wheel = Sculpt.lathe([[0, -0.017], [0.027, -0.017], [0.027, 0.017], [0, 0.017]], round: 0.008, around: 20)
        kit.form(.joined(around.map { leg.placed(at: .zero, turn: $0) }), Palette.steel, .metal, in: e)
        kit.form(.joined(around.map { wheel.placed(at: $0.act([0.235, 0.028, 0]), turn: $0 * turn(.pi / 2, [1, 0, 0])) }), Palette.ink, rough: 0.5, in: e)
    }

    private func bookshelf(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        let w: Float = 0.84, h: Float = 1.12, d: Float = 0.30
        for x in [-w / 2, w / 2] { kit.box([0.03, h, d], accent, at: [x, h / 2, 0], r: 0.006, .wood, in: e) }
        for i in 0...3 { kit.box([w, 0.028, d], accent, at: [0, 0.03 + Float(i) * (h - 0.045) / 3, 0], r: 0.006, .wood, in: e) }
        kit.box([w, h, 0.012], accent.mixed(Palette.white, 0.55), at: [0, h / 2, -d / 2 + 0.006], r: 0.002, in: e)
        var random = SeededRandom("books")
        for row in 0..<3 {
            let base = 0.045 + Float(row) * (h - 0.045) / 3
            books(from: -w / 2 + 0.04, to: [Float(0.22), 0.02, 0.32][row], at: [0, base, 0.02], tall: 0.18...0.28, &random, in: e)
        }
        kit.form(vessel(radius: 0.05, height: 0.17, wall: 0.006, base: 0.075, round: 0.03), Palette.marigold, at: [0.24, 0.416, 0.02], .ceramic, in: e)
        kit.box([0.15, 0.13, 0.17], Palette.blush, at: [0.31, 0.11, 0.02], r: 0.02, in: e)
        kit.plant(height: 0.46, leaves: 12, pot: Palette.white, seed: "shelf", in: e, at: [-0.22, h, 0])
        surface(f, w: w - 0.05, d: d - 0.05, y: h + 0.004)
    }

    /// 棚に立てた本。同じ色の本は1つの形にまとめる
    func books(from start: Float, to end: Float, at p: SIMD3<Float>, tall: ClosedRange<Float>, deep: Float = 0.19, _ random: inout SeededRandom, in e: Entity) {
        let covers = [Palette.tomato, Palette.marigold, Palette.teal, Palette.denim, Palette.blush, Palette.white, Palette.moss, Palette.ink]
        var shelves = [[Sculpt]](repeating: [], count: covers.count), bands = shelves
        var x = start
        while x < end {
            let thick = random.range(0.022...0.05), high = random.range(tall)
            let cover = Int(random.next() % 8), middle: Float = x + thick / 2
            shelves[cover].append(.block([thick, high, deep], r: 0.003, at: p + [middle, high / 2, 0]))
            // 背に入った帯
            if thick > 0.034 { bands[cover].append(.block([thick * 0.9, 0.022, 0.006], r: 0.002, at: p + [middle, high * 0.74, deep / 2 - 0.001])) }
            x += thick + 0.003
        }
        for (i, color) in covers.enumerated() {
            if !shelves[i].isEmpty { kit.form(.joined(shelves[i]), color, in: e) }
            if !bands[i].isEmpty { kit.form(.joined(bands[i]), color.mixed(Palette.white, 0.6), in: e) }
        }
    }

    private func sofa(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.pad([1.50, 0.20, 0.70], corner: 0.07, edge: 0.03), accent.mixed(Palette.ink, 0.08), at: [0, 0.21, 0], .fabric, in: e)
        // 背は上へいくほど薄く、少し後ろへ倒れる
        kit.form(.pad([1.46, 0.50, 0.20], corner: 0.09, edge: 0.07, fine: true) { p in [p.x, p.y, p.z * (1 - 0.35 * (p.y + 0.25)) - 0.10 * (p.y + 0.25)] },
                 accent, at: [0, 0.50, -0.25], .fabric, in: e)
        for x in [Float(-0.70), 0.70] {
            kit.form(.pad([0.19, 0.42, 0.74], corner: 0.09, edge: 0.085, fine: true) { p in [p.x * (1 + 0.10 * p.y), p.y - 0.10 * max(0, p.z), p.z] }, accent, at: [x, 0.36, 0], .fabric, in: e)
        }
        let light = accent.mixed(Palette.white, 0.10)
        for x in [Float(-0.305), 0.305] {
            kit.form(.pad([0.60, 0.16, 0.56], corner: 0.07, edge: 0.055, crown: 0.028, fine: true), light, at: [x, 0.375, 0.075], .fabric, in: e)
            kit.form(.pad([0.58, 0.15, 0.34], corner: 0.09, edge: 0.065, crown: 0.030, fine: true), light, at: [x, 0.60, -0.135], .fabric, turn: turn(1.33, [1, 0, 0]), in: e)
        }
        kit.form(Self.pillow([0.36, 0.15, 0.36]), Palette.marigold, at: [-0.42, 0.60, 0.02], .fabric, turn: turn(0.22, [0, 0, 1]) * turn(1.12, [1, 0, 0]), in: e)
        kit.form(Self.pillow([0.32, 0.13, 0.32]), Palette.white, at: [0.44, 0.58, 0.02], .fabric, turn: turn(-0.18, [0, 0, 1]) * turn(1.08, [1, 0, 0]), in: e)
        for x in [Float(-0.66), 0.66] {
            for z in [Float(-0.27), 0.27] { kit.form(.tube([[x * 1.03, 0.012, z * 1.05], [x, 0.12, z]], 0.013, end: 0.022, isSmooth: false), Palette.walnut, .wood, in: e) }
        }
        surface(f, 0, 0.06, w: 1.2, d: 0.48, y: 0.45)
    }

    private func lowTable(_ f: Furniture, _ accent: RGB) {
        kit.cylinder(0.27, 0.030, accent, at: [0, 0.312, 0], .wood, in: f.entity)
        for i in 0..<3 {
            let around = turn(Float(i) * 2 * .pi / 3 + 0.4, [0, 1, 0])
            kit.form(.tube([around.act([0.225, 0.012, 0]), around.act([0.155, 0.305, 0])], 0.011, end: 0.020, isSmooth: false), Palette.walnut, .wood, in: f.entity)
        }
        surface(f, w: 0.40, d: 0.40, y: 0.328)
    }

    private func beanbag(_ f: Furniture, _ accent: RGB) {
        // しずく形の袋を、後ろへ寄せて真ん中を座った形にへこませる
        let body = Sculpt.lathe([
            [0, 0], [0.27, 0], [0.365, 0.09], [0.355, 0.22], [0.27, 0.38], [0.15, 0.52], [0.055, 0.585], [0.03, 0.62], [0, 0.625],
        ], round: 0.10, around: 64) { p in
            let tall: Float = p.y / 0.62, angle: Float = atan2(p.z, p.x)
            let side: Float = p.x * p.x / 0.055, front: Float = (p.z - 0.10) * (p.z - 0.10) / 0.045
            let seat: Float = exp(-(side + front)) * Ease.smooth(0.10, 0.34, p.y)
            let wide: Float = sin(angle * 8) * 0.010 * Ease.smooth(0.35, 0.95, tall), narrow: Float = sin(angle * 13 + p.y * 9) * 0.004
            let swell: Float = 1 + (wide + narrow) * 4
            let q = p * SIMD3<Float>(swell, 1, swell)
            return SIMD3<Float>(q.x, q.y - 0.10 * seat, q.z - 0.17 * tall * tall)
        }
        kit.form(body, accent, .fabric, in: f.entity)
        surface(f, w: 0.36, d: 0.30, y: 0.42)
    }

    private func tvStand(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.box([1.20, 0.30, 0.34], accent, at: [0, 0.21, 0], r: 0.014, .wood, in: e)
        for x in [Float(-0.3), 0.3] {
            kit.box([0.56, 0.24, 0.014], Palette.white, at: [x, 0.21, 0.172], r: 0.006, in: e)
            kit.cylinder(0.020, 0.024, accent, at: [x + (x < 0 ? 0.21 : -0.21), 0.21, 0.188], r: 0.006, .wood, turn: turn(.pi / 2, [1, 0, 0]), in: e)
        }
        for x in [Float(-0.52), 0.52] {
            for z in [Float(-0.11), 0.11] { kit.form(.tube([[x * 1.02, 0.010, z * 1.08], [x, 0.07, z]], 0.011, end: 0.018, isSmooth: false), Palette.walnut, .wood, in: e) }
        }
        kit.box([0.96, 0.56, 0.026], Palette.ink, at: [0, 0.72, -0.05], r: 0.010, rough: 0.35, in: e)
        let screen = kit.box([0.93, 0.53, 0.004], RGB(0x3D5366), at: [0, 0.72, -0.036], r: 0.001, rough: 0.2, in: e)
        lamp(f, screen, at: [0, 0.7, 0.3], color: RGB(0x8FB9DC), intensity: 600)
        kit.form(.pad([0.34, 0.014, 0.18], corner: 0.06, edge: 0.006), Palette.ink, at: [0, 0.368, -0.05], rough: 0.4, in: e)
        kit.cylinder(0.022, 0.10, Palette.ink, at: [0, 0.41, -0.06], rough: 0.4, in: e)
        kit.form(vessel(radius: 0.026, height: 0.15, wall: 0.004, base: 0.048, round: 0.03), Palette.teal, at: [0.48, 0.36, 0.02], .ceramic, in: e)
        surface(f, 0, 0.08, w: 1.1, d: 0.14, y: 0.364)
    }

    private func floorLamp(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.form(.lathe([[0, 0], [0.14, 0], [0.138, 0.018], [0.03, 0.030], [0.011, 0.055], [0, 0.055]], round: 0.010), Palette.ink, rough: 0.4, in: e)
        kit.cylinder(0.011, 1.22, Palette.ink, at: [0, 0.62, 0], rough: 0.4, in: e)
        let cover = kit.form(shade(top: 0.125, bottom: 0.185, height: 0.25), accent.mixed(Palette.white, 0.25), at: [0, 1.19, 0], .fabric, in: e)
        lamp(f, cover, at: [0, 1.12, 0.05], color: RGB(0xFFC27E), intensity: 9000)
    }

    private func bed(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        let top = AreaKind.bed.height * 0.80, depth: Float = 0.72
        kit.box([2.04, 0.13, depth], Palette.oak, at: [0, 0.185, 0], r: 0.018, .wood, in: e)
        for x in [Float(-0.93), 0.93] {
            for z in [Float(-0.29), 0.29] { kit.form(.tube([[x, 0.014, z], [x, 0.13, z]], 0.018, end: 0.026, isSmooth: false), Palette.oak, .wood, in: e) }
        }
        kit.form(.pad([0.055, 0.80, depth], corner: 0.022, edge: 0.022) { p in [p.x, p.y + 0.05 * (1 - p.z * p.z / 0.13) * Ease.smooth(-0.1, 0.4, p.y), p.z] },
                 Palette.oak, at: [-1.0, 0.41, 0], .wood, in: e)
        kit.form(.pad([1.96, top - 0.22, depth - 0.05], corner: 0.07, edge: 0.045, crown: 0.008), Palette.white, at: [0.02, 0.22 + (top - 0.22) / 2, 0], .fabric, in: e)
        bedding(f, accent, top: top, width: depth)
    }

    /// 掛け布団と枕。体の上で平らに広がり、両脇で垂れる
    func bedding(_ f: Furniture, _ accent: RGB, top: Float, width: Float, drop: Float = 0.17, cushion: RGB? = Palette.marigold) {
        let e = f.entity
        kit.form(quilt(length: 1.30, width: width - 0.035, drop: drop, loft: 0.045), accent, at: [-0.29, top + 0.008, 0], .fabric, in: e)
        kit.form(quilt(length: 0.27, width: width - 0.004, drop: drop - 0.005, loft: 0.040), accent.mixed(Palette.white, 0.75), at: [-0.37, top + 0.022, 0], .fabric, in: e)
        kit.form(Self.pillow([0.38, 0.17, 0.56], pinch: 0.06), Palette.white, at: [-0.75, top + 0.075, 0], .fabric, turn: turn(0.20, [0, 0, 1]), in: e)
        if let cushion {
            kit.form(Self.pillow([0.30, 0.13, 0.30]), cushion, at: [-0.60, top + 0.135, 0.05], .fabric, turn: turn(0.5, [0, 1, 0]) * turn(0.55, [0, 0, 1]), in: e)
        }
        surface(f, 0.36, 0, w: 1.22, d: width - 0.1, y: top + 0.056)
        surface(f, -0.5, 0, w: 0.7, d: width - 0.1, y: top + 0.03)
    }

    /// 台の上から両脇へ垂れる掛け布。頭側の端が原点で、+x へ伸びる
    func quilt(length: Float, width: Float, drop: Float, loft: Float) -> Sculpt {
        let bend: Float = 0.05, flat = width / 2 - bend, arc = bend * .pi / 2, reach = flat + arc + drop - bend
        return .cloth(34, max(8, Int(length * 22)), thickness: loft, hem: 0.035) { u, v in
            let s = (u - 0.5) * 2, d = abs(s) * reach, x = v * length
            var z = d, y: Float = 0
            if d > flat + arc {
                (z, y) = (flat + bend, -bend - (d - flat - arc))
            } else if d > flat {
                let a = (d - flat) / bend
                (z, y) = (flat + bend * sin(a), -bend * (1 - cos(a)))
            }
            // 垂れた所は波打ち、上は体に沿ってゆるくうねる
            let hang = Ease.smooth(0, drop, -y)
            z += (0.5 + 0.5 * sin(x * 17 + s * 2)) * 0.012 * hang - 0.014 * hang
            y += (sin(x * 9 + s * 3.1) + sin(x * 5.3 - s * 5)) * 0.0045 * (1 - hang) + sin(x * 11) * 0.010 * hang
            return [x, y, s < 0 ? -z : z]
        }
    }

    private func sideTable(_ f: Furniture) {
        let e = f.entity
        // 天板から台座まで、ひと続きの一本脚
        kit.form(.lathe([
            [0, 0], [0.132, 0], [0.130, 0.012], [0.040, 0.040], [0.017, 0.10], [0.017, 0.34], [0.045, 0.415], [0.200, 0.430], [0.200, 0.454], [0, 0.454],
        ], round: 0.022, around: 48), Palette.white, rough: 0.4, in: e)
        kit.form(.lathe([[0, 0], [0.046, 0], [0.038, 0.03], [0.030, 0.055], [0, 0.055]], round: 0.010), Palette.walnut, at: [-0.03, 0.454, -0.03], .wood, in: e)
        let globe = kit.ball([0.20, 0.19, 0.20], RGB(0xFFF4DF), at: [-0.03, 0.592, -0.03], rough: 0.4, in: e)
        lamp(f, globe, at: [-0.03, 0.78, 0], color: RGB(0xFFBE78), intensity: 7000)
        kit.box([0.12, 0.022, 0.16], Palette.tomato, at: [0.09, 0.466, 0.06], r: 0.004, turn: turn(0.3, [0, 1, 0]), in: e)
        surface(f, w: 0.26, d: 0.26, y: 0.456)
    }

    private func clothesRack(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        // 1本の棒を曲げた枠
        kit.form(.tube([
            [-0.46, 0.02, 0], [-0.46, 0.66, 0], [-0.46, 1.28, 0], [-0.44, 1.355, 0], [-0.37, 1.375, 0], [0, 1.375, 0], [0.37, 1.375, 0], [0.44, 1.355, 0], [0.46, 1.28, 0], [0.46, 0.66, 0], [0.46, 0.02, 0],
        ], 0.012), Palette.ink, rough: 0.4, in: e)
        for x in [Float(-0.46), 0.46] { kit.form(.tube([[x, 0.016, -0.185], [x, 0.030, 0], [x, 0.016, 0.185]], 0.013), Palette.ink, rough: 0.4, in: e) }
        for (i, color) in [accent, Palette.white, Palette.denim, Palette.moss, accent.mixed(Palette.white, 0.4), Palette.ink].enumerated() {
            let tall: Float = [0.62, 0.52, 0.70, 0.56, 0.60, 0.74][i], x = -0.32 + Float(i) * 0.125
            let sway = turn(Float(i % 3 - 1) * 0.06, [0, 1, 0])
            kit.form(garment(tall, seed: Float(i)), color, at: [x, 1.325 - tall, 0], .fabric, turn: sway, in: e)
            kit.form(.tube([[x, 1.31, 0], [x, 1.35, 0.004], [x, 1.385, 0.016], [x, 1.398, 0], [x, 1.385, -0.016]], 0.0035, around: 6), Palette.steel, .metal, in: e)
        }
        kit.box([0.86, 0.025, 0.32], Palette.oak, at: [0, 0.14, 0], r: 0.008, .wood, in: e)
        kit.box([0.30, 0.13, 0.24], Palette.stone, at: [-0.22, 0.218, 0], r: 0.012, in: e)
        kit.box([0.31, 0.03, 0.25], Palette.stone.mixed(Palette.white, 0.3), at: [-0.22, 0.285, 0], r: 0.010, in: e)
        surface(f, 0.15, 0, w: 0.4, d: 0.26, y: 0.156)
    }

    /// ハンガーに掛かった服。肩から下へ広がり、裾が波打つ
    func garment(_ tall: Float, seed: Float) -> Sculpt {
        let rows: [(y: Float, thick: Float, wide: Float)] = [
            (0, 0.001, 0.150), (0, 0.026, 0.172), (0.012, 0.029, 0.175), (tall * 0.25, 0.026, 0.166), (tall * 0.5, 0.024, 0.160), (tall * 0.72, 0.025, 0.162),
            (tall - 0.10, 0.026, 0.168), (tall - 0.065, 0.024, 0.150), (tall - 0.030, 0.021, 0.090), (tall - 0.008, 0.016, 0.050), (tall, 0.010, 0.036), (tall, 0.001, 0.010),
        ]
        return .loft(rows.map { .init(y: $0.y, half: [$0.thick, $0.wide], corner: $0.thick) }, around: 44, isStanding: true) { p in
            let low = 1 - p.y / tall
            return [p.x + sin(p.z * 42 + seed * 1.7) * 0.011 * low, p.y, p.z]
        }
    }

    private func basket(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        // 編み目。段ごとに半目ずらす
        let rows = 9, weave = Sculpt.loft((0...(rows * 2)).map { i in
            let t = Float(i) / Float(rows * 2), r = 0.178 + 0.030 * t
            return .init(y: 0.36 * t, half: [r, r], corner: r)
        } + [0.196, 0.186].map { .init(y: 0.362, half: [$0, $0], corner: $0) } + [.init(y: 0.24, half: [0.180, 0.180], corner: 0.180), .init(y: 0.24, half: [0.002, 0.002], corner: 0.002)], around: 96) { p in
            let row = (p.y / 0.36 * Float(rows)), out = simd_length(SIMD2(p.x, p.z))
            guard out > 0.17, p.y < 0.359 else { return p }
            let bump = 0.006 * sin(atan2(p.z, p.x) * 16 + (Int(row).isMultiple(of: 2) ? 0 : .pi)) * abs(sin(row * .pi))
            return [p.x * (1 + bump / out), p.y, p.z * (1 + bump / out)]
        }
        kit.form(weave, RGB(0xD9B88C), rough: 0.9, in: e)
        kit.form(.torus(0.203, 0.013), RGB(0xC49E6E), at: [0, 0.358, 0], rough: 0.9, in: e)
        for side in [Float(-1), 1] {
            kit.form(.tube([[side * 0.205, 0.33, -0.06], [side * 0.222, 0.40, -0.045], [side * 0.222, 0.40, 0.045], [side * 0.205, 0.33, 0.06]], 0.010), RGB(0xC49E6E), rough: 0.9, in: e)
        }
        kit.form(Self.heap([0.37, 0.19, 0.36], seed: 1.3), accent, at: [0, 0.335, 0], .fabric, in: e)
        kit.form(Self.heap([0.24, 0.13, 0.21], seed: 4.0), Palette.white, at: [0.05, 0.415, 0.04], .fabric, in: e)
    }

    // MARK: - 敷物

    func mat(_ size: SIMD2<Float>, corner: Float, thick: Float, _ color: RGB, at y: Float, in e: Entity) {
        kit.form(.pad([size.x, thick, size.y], corner: corner, edge: min(thick * 0.48, 0.007)), color, at: [0, y, 0], .fabric, in: e)
    }

    private func bathMat(_ f: Furniture, _ accent: RGB) {
        mat([0.66, 0.44], corner: 0.09, thick: 0.018, accent, at: 0.006, in: f.entity)
        mat([0.54, 0.32], corner: 0.05, thick: 0.006, accent.mixed(Palette.white, 0.22), at: 0.0145, in: f.entity)
    }

    private func rug(_ f: Furniture, _ accent: RGB) {
        mat([2.15, 0.78], corner: 0.388, thick: 0.014, accent, at: 0.003, in: f.entity)
        mat([1.98, 0.61], corner: 0.303, thick: 0.004, RGB(0xF3E3C3), at: 0.0095, in: f.entity)
        mat([1.90, 0.53], corner: 0.263, thick: 0.004, accent.mixed(Palette.white, 0.10), at: 0.0115, in: f.entity)
    }

    private func roundRug(_ f: Furniture, _ accent: RGB) {
        for (i, radius) in [Float(0.75), 0.64, 0.60, 0.34, 0.30].enumerated() {
            let color = i.isMultiple(of: 2) ? accent.mixed(Palette.white, Float(i) * 0.06) : RGB(0xF3E3C3)
            kit.cylinder(radius, 0.012, color, at: [0, 0.004 + Float(i) * 0.0025, 0], r: 0.004, .fabric, in: f.entity)
        }
    }

    private func runner(_ f: Furniture, _ accent: RGB) {
        mat([0.62, 1.44], corner: 0.03, thick: 0.014, accent, at: 0.006, in: f.entity)
        for z in [Float(-1), 1] {
            for (offset, wide) in [(Float(0.60), Float(0.05)), (0.53, 0.018)] { kit.box([0.60, 0.004, wide], Palette.white, at: [0, 0.0135, z * offset], r: 0.001, .fabric, in: f.entity) }
            // 端の房
            for i in 0..<16 { kit.box([0.014, 0.008, 0.05], Palette.white, at: [-0.285 + Float(i) * 0.038, 0.006, z * 0.735], r: 0.003, in: f.entity) }
        }
    }

    // MARK: - 水回り

    private func tub(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        let h = AreaKind.bath.height * 0.86, w: Float = 0.80, d: Float = 1.42, t: Float = 0.08
        // 外側を上り、縁を越えて、丸い底まで続く1枚の湯船
        let profile = Sculpt.rounded([
            [0.39, 0.012], [0.05, 0.012], [0.035, 0.05], [0.012, h - 0.05], [0, h - 0.045], [0, h], [0.072, h], [0.10, h * 0.74], [0.17, 0.10], [0.39, 0.09],
        ], 0.022)
        kit.form(.loft(profile.map { .init(y: $0.y, half: [w / 2 - $0.x, d / 2 - $0.x], corner: max(0.17 - $0.x * 0.4, 0.002)) }, around: 64), accent, .ceramic, in: e)
        kit.form(.pad([w - 0.19, 0.02, d - 0.19], corner: 0.13, edge: 0.004), RGB(0x86CFD8), at: [0, h * 0.74, 0], rough: 0.06, in: e)
        duck(at: [0.10, h * 0.74 + 0.045, 0.24], in: e)
        // シャワー
        let back = -d / 2 + 0.04
        kit.form(.tube([[0, h - 0.02, back], [0, h + 0.60, back], [0, h + 1.10, back], [0, h + 1.20, back + 0.05], [0, h + 1.19, back + 0.14]], 0.013), Palette.steel, .metal, in: e)
        kit.form(.lathe([[0, 0], [0.066, 0], [0.066, 0.012], [0.020, 0.032], [0.016, 0.05], [0, 0.05]], round: 0.006), Palette.steel, at: [0, h + 1.145, back + 0.155], .metal, in: e)
        kit.form(.tube([[0, h + 0.04, back + 0.02], [0, h + 0.06, back + 0.10], [0, h + 0.03, back + 0.135]], 0.016, end: 0.013), Palette.steel, .metal, in: e)
        for x in [Float(-0.07), 0.07] { kit.cylinder(0.022, 0.03, Palette.steel, at: [x, h + 0.02, back], r: 0.008, .metal, in: e) }
        surface(f, w: w - t, d: d - t, y: h * 0.74 + 0.012)
    }

    func duck(at position: SIMD3<Float>, in e: Entity) {
        let duck = Entity()
        duck.position = position
        duck.orientation = turn(0.8, [0, 1, 0])
        e.addChild(duck)
        // 尻尾の上がった胴
        kit.form(.pad([0.145, 0.10, 0.19], corner: 0.072, edge: 0.05, fine: true) { p in [p.x * (1 - 1.6 * max(0, -p.z - 0.03)), p.y + 5 * max(0, -p.z - 0.03) * max(0, -p.z - 0.03) * 1.6, p.z] },
                 Palette.marigold, rough: 0.35, in: duck)
        kit.ball([0.10, 0.10, 0.10], Palette.marigold, at: [0, 0.085, 0.055], rough: 0.35, in: duck)
        kit.form(.pad([0.048, 0.014, 0.045], corner: 0.020, edge: 0.006), Palette.tomato, at: [0, 0.078, 0.112], in: duck)
        for x in [Float(-1), 1] {
            kit.ball([0.014, 0.017, 0.010], Palette.ink, at: [x * 0.030, 0.099, 0.092], rough: 0.2, in: duck)
            kit.ball([0.028, 0.050, 0.095], Palette.marigold.mixed(Palette.tomato, 0.10), at: [x * 0.068, 0.018, -0.012], rough: 0.35, turn: turn(0.35, [1, 0, 0]), in: duck)
        }
    }

    private func bathStool(_ f: Furniture, _ accent: RGB) {
        kit.form(.lathe([[0, 0], [0.122, 0], [0.112, 0.19], [0.148, 0.228], [0.150, 0.262], [0.128, 0.266], [0, 0.256]], round: 0.014, around: 48), accent, rough: 0.35, in: f.entity)
        kit.cylinder(0.030, 0.012, accent.mixed(Palette.ink, 0.25), at: [0, 0.254, 0], r: 0.004, in: f.entity)
        surface(f, w: 0.22, d: 0.22, y: 0.268)
    }

    private func bucket(_ f: Furniture, _ accent: RGB) {
        kit.form(.lathe([[0, 0.004], [0.088, 0.004], [0.112, 0.095], [0.120, 0.098], [0.120, 0.108], [0.106, 0.106], [0.082, 0.020], [0, 0.018]], round: 0.006, around: 48), accent, rough: 0.35, in: f.entity)
    }

    /// 肩の丸い詰め替えボトル
    private func bottle(_ color: RGB, at p: SIMD3<Float>, in e: Entity) {
        kit.form(.loft([
            .init(y: 0, half: [0.001, 0.001], corner: 0.001), .init(y: 0, half: [0.031, 0.024], corner: 0.014), .init(y: 0.006, half: [0.036, 0.029], corner: 0.018),
            .init(y: 0.118, half: [0.036, 0.029], corner: 0.018), .init(y: 0.136, half: [0.032, 0.026], corner: 0.018), .init(y: 0.148, half: [0.018, 0.017], corner: 0.016),
            .init(y: 0.152, half: [0.012, 0.012], corner: 0.012), .init(y: 0.162, half: [0.012, 0.012], corner: 0.012), .init(y: 0.162, half: [0.001, 0.001], corner: 0.001),
        ], around: 28), color, at: p, rough: 0.35, in: e)
        kit.form(.tube([[0, 0.16, 0], [0, 0.185, 0], [0, 0.192, 0.012], [0, 0.186, 0.030]].map { $0 + p }, 0.007, end: 0.005), Palette.white, rough: 0.4, in: e)
    }

    private func bathRack(_ f: Furniture) {
        let e = f.entity
        for x in [Float(-0.245), 0.245] {
            kit.form(.tube([[x, 0.010, -0.058], [x, 0.30, -0.058], [x, 0.50, -0.058], [x, 0.525, -0.03], [x, 0.525, 0.03], [x, 0.50, 0.058], [x, 0.30, 0.058], [x, 0.010, 0.058]], 0.008), Palette.steel, .metal, in: e)
        }
        for y in [Float(0.16), 0.45] { kit.form(.pad([0.49, 0.016, 0.125], corner: 0.016, edge: 0.005), Palette.white, at: [0, y, 0], rough: 0.4, in: e) }
        for (i, color) in [Palette.teal, Palette.blush, Palette.white].enumerated() { bottle(color, at: [Float(i) * 0.14 - 0.14, 0.458, 0], in: e) }
        kit.form(Self.heap([0.24, 0.10, 0.12], seed: 2.2), RGB(0xE9E2D4), at: [-0.06, 0.215, 0], .fabric, in: e)
    }

    private func washer(_ f: Furniture, _ accent: RGB) {
        let e = f.entity, facing = turn(.pi / 2, [1, 0, 0])
        kit.box([0.57, 0.84, 0.55], accent, at: [0, 0.455, 0], r: 0.03, rough: 0.35, in: e)
        for x in [Float(-0.22), 0.22] { for z in [Float(-0.2), 0.2] { kit.cylinder(0.024, 0.04, Palette.ink, at: [x, 0.022, z], in: e) } }
        // 枠・ガラス・取っ手のある丸窓
        kit.form(.lathe([[0.135, 0], [0.200, 0], [0.196, 0.026], [0.150, 0.034], [0.140, 0.010], [0.135, 0]], round: 0.010, around: 56), Palette.steel, at: [0, 0.44, 0.272], .metal, turn: facing, in: e)
        kit.ball([0.29, 0.29, 0.07], RGB(0x3A4F5E), at: [0, 0.44, 0.276], rough: 0.08, in: e)
        kit.box([0.022, 0.075, 0.018], Palette.steel, at: [0.178, 0.44, 0.306], r: 0.007, .metal, in: e)
        kit.box([0.565, 0.11, 0.012], accent.mixed(Palette.stone, 0.35), at: [0, 0.800, 0.274], r: 0.005, rough: 0.35, in: e)
        kit.box([0.15, 0.045, 0.010], Palette.ink, at: [0.04, 0.800, 0.281], r: 0.004, rough: 0.2, in: e)
        kit.cylinder(0.030, 0.022, Palette.white, at: [0.195, 0.800, 0.289], r: 0.006, rough: 0.35, turn: facing, in: e)
        kit.box([0.15, 0.07, 0.008], accent, at: [-0.185, 0.800, 0.280], r: 0.0035, rough: 0.35, in: e)
        surface(f, w: 0.5, d: 0.48, y: 0.884)
    }

    private func toilet(_ f: Furniture) {
        // 背もたれ側が -x
        let e = Entity()
        e.position = [-0.27, 0, 0]
        f.entity.addChild(e)
        let h = AreaKind.toilet.height, cover = RGB(0xEFE9DF)
        // 足元でくびれ、口へ向かって前へせり出す便器
        let rings: [(y: Float, half: SIMD2<Float>, shift: Float)] = [
            (0.004, [0.002, 0.002], 0.24), (0.004, [0.175, 0.105], 0.24), (0.020, [0.190, 0.118], 0.24), (0.10, [0.172, 0.108], 0.235), (0.18, [0.180, 0.118], 0.245),
            (0.27, [0.222, 0.152], 0.282), (0.35, [0.262, 0.184], 0.318), (0.395, [0.274, 0.196], 0.328), (0.418, [0.274, 0.197], 0.329), (0.427, [0.264, 0.188], 0.329), (0.427, [0.002, 0.002], 0.329),
        ]
        kit.form(.loft(rings.map { .init(y: $0.y, half: $0.half, corner: $0.half.y * 0.98, shift: [$0.shift, 0]) }, around: 56), Palette.white, .ceramic, in: e)
        kit.form(.pad([0.53, 0.016, 0.385], corner: 0.19, edge: 0.007), Palette.white, at: [0.335, 0.434, 0], rough: 0.35, in: e)
        kit.form(.pad([0.515, 0.028, 0.375], corner: 0.186, edge: 0.012, crown: 0.008), cover, at: [0.330, 0.456, 0], rough: 0.35, in: e)
        kit.form(.pad([0.20, h * 0.62, 0.42], corner: 0.05, edge: 0.03) { p in [p.x, p.y, p.z * (1 + 0.10 * p.y)] }, Palette.white, at: [0.02, h * 0.74, 0], .ceramic, in: e)
        kit.form(.pad([0.225, 0.036, 0.45], corner: 0.055, edge: 0.014, crown: 0.004), Palette.white, at: [0.02, h * 1.06, 0], .ceramic, in: e)
        kit.cylinder(0.024, 0.014, Palette.steel, at: [0.02, h * 1.10, 0], r: 0.005, .metal, in: e)
        surface(f, 0.08, 0, w: 0.42, d: 0.32, y: 0.466)
    }

    private func basin(_ f: Furniture) {
        let e = f.entity
        kit.box([0.62, 0.46, 0.35], Palette.oak, at: [0, 0.28, 0], r: 0.014, .wood, in: e)
        kit.box([0.56, 0.05, 0.30], Palette.walnut, at: [0, 0.030, -0.01], r: 0.006, .wood, in: e)
        for x in [Float(-0.151), 0.151] {
            kit.box([0.290, 0.42, 0.014], Palette.oak, at: [x, 0.28, 0.179], r: 0.005, .wood, in: e)
            kit.form(.tube([[x * 0.20, 0.36, 0.190], [x * 0.20, 0.42, 0.190]], 0.006, isSmooth: false), Palette.walnut, .wood, in: e)
        }
        kit.box([0.66, 0.036, 0.40], Palette.white, at: [0, 0.53, 0], r: 0.012, rough: 0.25, in: e)
        // 置き型の洗面ボウル
        kit.form(.lathe([[0, 0], [0.085, 0], [0.150, 0.060], [0.155, 0.095], [0.146, 0.096], [0.120, 0.040], [0, 0.028]], round: 0.018, around: 56), Palette.white, at: [-0.10, 0.546, 0.02], .ceramic, in: e)
        kit.cylinder(0.123, 0.006, RGB(0xB9DCE0), at: [-0.10, 0.596, 0.02], rough: 0.06, in: e)
        kit.form(.tube([[-0.10, 0.548, -0.150], [-0.10, 0.66, -0.155], [-0.10, 0.745, -0.135], [-0.10, 0.755, -0.085], [-0.10, 0.715, -0.055]], 0.011), Palette.steel, .metal, in: e)
        kit.cylinder(0.021, 0.018, Palette.steel, at: [-0.10, 0.556, -0.150], r: 0.006, .metal, in: e)
        kit.plant(height: 0.26, leaves: 8, pot: Palette.teal, seed: "basin", in: e, at: [0.21, 0.55, -0.02])
    }

    /// 芯のある巻き紙。軸は y
    static func roll(radius: Float, core: Float, height: Float) -> Sculpt {
        .lathe([[core, 0], [core, -height / 2], [radius, -height / 2], [radius, height / 2], [core, height / 2], [core, 0]], round: 0.006, around: 36)
    }

    private func rolls(_ f: Furniture) {
        for (x, y) in [(Float(-0.065), Float(0.06)), (0.065, 0.06), (0, 0.172)] {
            kit.form(Self.roll(radius: 0.063, core: 0.021, height: 0.11), Palette.white, at: [x, y, 0], rough: 1, in: f.entity)
            kit.form(Self.roll(radius: 0.022, core: 0.018, height: 0.108), RGB(0xC9A97F), at: [x, y, 0], rough: 1, in: f.entity)
        }
    }

    private func trashBin(_ f: Furniture, _ accent: RGB) {
        kit.form(.lathe([[0, 0], [0.076, 0], [0.092, 0.205], [0, 0.205]], round: 0.012, around: 40), accent, rough: 0.5, in: f.entity)
        kit.form(.lathe([[0, 0.200], [0.095, 0.200], [0.095, 0.216], [0.060, 0.238], [0, 0.244]], round: 0.010, around: 40), Palette.white, rough: 0.45, in: f.entity)
        kit.cylinder(0.024, 0.014, accent, at: [0, 0.248, 0], r: 0.005, rough: 0.5, in: f.entity)
    }

    // MARK: - キッチン・玄関

    private func kitchen(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.box([1.50, 0.70, 0.50], accent, at: [0, 0.43, -0.01], r: 0.010, rough: 0.5, in: e)
        kit.box([1.46, 0.08, 0.44], Palette.ink, at: [0, 0.045, -0.03], r: 0.006, in: e)
        for x in [Float(-0.5), 0, 0.5] {
            for (y, tall) in [(Float(0.685), Float(0.165)), (0.340, 0.500)] {
                kit.box([0.485, tall, 0.018], accent.mixed(Palette.white, 0.12), at: [x, y, 0.248], r: 0.007, rough: 0.5, in: e)
                let bar = y + tall / 2 - 0.045
                kit.form(.tube([[x - 0.085, bar, 0.255], [x - 0.080, bar, 0.278], [x, bar, 0.280], [x + 0.080, bar, 0.278], [x + 0.085, bar, 0.255]], 0.006), Palette.steel, .metal, in: e)
            }
        }
        // 天板と流しは1枚の板から。上面の途中で流しの口へ寄り、そのまま底へ下りる
        let sink = SIMD2<Float>(-0.44, 0.02), bowl = SIMD2<Float>(0.23, 0.165)
        func outer(_ y: Float, _ inset: Float) -> Sculpt.Ring { .init(y: y, half: [0.75 - inset, 0.28 - inset], corner: 0.014) }
        func inner(_ y: Float, _ inset: Float) -> Sculpt.Ring { .init(y: y, half: bowl - inset, corner: 0.05 - inset * 0.5, shift: sink) }
        kit.form(.loft([
            outer(0.785, 0.20), outer(0.785, 0.004), outer(0.789, 0), outer(0.850, 0), outer(0.856, 0.002), outer(0.858, 0.008), outer(0.858, 0.020),
            inner(0.858, -0.012), inner(0.858, -0.004), inner(0.855, 0), inner(0.848, 0.002), inner(0.806, 0.008), inner(0.797, 0.020), inner(0.796, 0.05), inner(0.794, 0.165),
        ], around: 72), RGB(0xD3D8DA), rough: 0.28, in: e)
        kit.cylinder(0.024, 0.006, Palette.ink, at: [sink.x, 0.799, sink.y], in: e)
        kit.form(.tube([[-0.44, 0.858, -0.19], [-0.44, 1.02, -0.195], [-0.44, 1.115, -0.165], [-0.44, 1.120, -0.09], [-0.44, 1.065, -0.055]], 0.011), Palette.steel, .metal, in: e)
        kit.form(.pad([0.50, 0.010, 0.36], corner: 0.02, edge: 0.004), Palette.ink, at: [0.40, 0.862, 0.02], rough: 0.12, in: e)
        for x in [Float(0.30), 0.53] { kit.form(.torus(0.082, 0.0035), Palette.steel, at: [x, 0.867, 0.02], .metal, in: e) }
        kettle(at: [0.30, 0.867, 0.02], in: e)
        surface(f, 0, 0.02, w: 1.4, d: 0.46, y: 0.862)
    }

    private func kettle(at p: SIMD3<Float>, in e: Entity) {
        kit.form(.lathe([[0, 0], [0.090, 0], [0.104, 0.030], [0.092, 0.095], [0.052, 0.130], [0.050, 0.138], [0, 0.146]], round: 0.022, around: 48), Palette.marigold, at: p, .ceramic, in: e)
        kit.ball([0.030, 0.030, 0.030], Palette.ink, at: p + [0, 0.158, 0], in: e)
        kit.form(.tube([[0.085, 0.045, 0], [0.125, 0.075, 0], [0.150, 0.125, 0]].map { $0 + p }, 0.017, end: 0.010), Palette.marigold, .ceramic, in: e)
        kit.form(.tube([[-0.070, 0.115, 0], [-0.075, 0.185, 0], [0, 0.222, 0], [0.070, 0.185, 0], [0.062, 0.120, 0]].map { $0 + p }, 0.008), Palette.ink, in: e)
    }

    private func fridge(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.box([0.55, 1.33, 0.47], accent, at: [0, 0.695, -0.045], r: 0.03, rough: 0.35, in: e)
        kit.box([0.50, 0.05, 0.42], Palette.ink, at: [0, 0.030, -0.04], r: 0.006, in: e)
        // 上下の扉を、本体から浮かせて閉じ目を見せる
        kit.box([0.55, 0.485, 0.07], accent, at: [0, 1.1175, 0.230], r: 0.024, rough: 0.35, in: e)
        kit.box([0.55, 0.825, 0.07], accent, at: [0, 0.4525, 0.230], r: 0.024, rough: 0.35, in: e)
        for (y, tall) in [(Float(1.06), Float(0.24)), (0.66, 0.30)] {
            kit.form(.tube([[-0.21, y - tall / 2, 0.262], [-0.21, y - tall / 2 + 0.012, 0.290], [-0.21, y, 0.292], [-0.21, y + tall / 2 - 0.012, 0.290], [-0.21, y + tall / 2, 0.262]], 0.009), Palette.steel, .metal, in: e)
        }
        kit.box([0.08, 0.10, 0.004], Palette.tomato, at: [0.10, 1.16, 0.267], r: 0.001, turn: turn(0.1, [0, 0, 1]), in: e)
        kit.box([0.09, 0.07, 0.004], Palette.marigold, at: [0.0, 1.05, 0.267], r: 0.001, turn: turn(-0.12, [0, 0, 1]), in: e)
        for (x, y) in [(Float(0.105), Float(1.198)), (0.004, 1.078)] { kit.cylinder(0.010, 0.010, Palette.white, at: [x, y, 0.271], turn: turn(.pi / 2, [1, 0, 0]), in: e) }
        surface(f, w: 0.46, d: 0.44, y: 1.364)
    }

    private func shoeCabinet(_ f: Furniture, _ accent: RGB) {
        let e = f.entity
        kit.box([0.86, 0.57, 0.31], Palette.white, at: [0, 0.345, 0], r: 0.014, in: e)
        kit.box([0.80, 0.07, 0.26], accent.mixed(Palette.ink, 0.35), at: [0, 0.036, -0.01], r: 0.006, .wood, in: e)
        for x in [Float(-0.2125), 0.2125] {
            kit.box([0.415, 0.53, 0.016], Palette.white, at: [x, 0.345, 0.160], r: 0.007, in: e)
            kit.form(.tube([[x * 0.13, 0.38, 0.172], [x * 0.13, 0.47, 0.172]], 0.007, isSmooth: false), accent, .wood, in: e)
        }
        kit.box([0.90, 0.03, 0.35], accent, at: [0, 0.645, 0], r: 0.010, .wood, in: e)
        kit.plant(height: 0.42, leaves: 9, pot: Palette.tomato, seed: "entry", in: e, at: [0.24, 0.66, 0])
        kit.form(.lathe([[0, 0], [0.050, 0], [0.076, 0.024], [0.070, 0.026], [0.046, 0.008], [0, 0.007]], round: 0.005, around: 40), Palette.teal, at: [-0.2, 0.660, 0], .ceramic, in: e)
        surface(f, w: 0.8, d: 0.26, y: 0.662)
    }

    /// 靴の甲と底。つま先が -z
    static func shoe(_ size: Float = 1, around: Int = 44) -> (upper: Sculpt, sole: Sculpt) {
        // 底から甲を越えて、履き口の中まで続く
        let rings: [(y: Float, half: SIMD2<Float>, shift: Float)] = [
            (0.036, [0.002, 0.002], 0), (0.036, [0.047, 0.130], 0), (0.048, [0.053, 0.137], 0), (0.066, [0.053, 0.130], 0.004), (0.082, [0.049, 0.108], 0.020), (0.096, [0.044, 0.082], 0.042),
            (0.110, [0.041, 0.066], 0.056), (0.116, [0.038, 0.062], 0.058), (0.112, [0.032, 0.055], 0.058), (0.070, [0.032, 0.055], 0.055), (0.068, [0.002, 0.002], 0.055),
        ]
        return (
            .loft(rings.map { .init(y: $0.y * size, half: $0.half * size, corner: $0.half.x * 0.96 * size, shift: [0, $0.shift * size]) }, around: around),
            Sculpt.pad(SIMD3<Float>(0.118, 0.030, 0.290) * size, corner: 0.056 * size, edge: 0.012 * size).placed(at: [0, 0.027 * size, 0])
        )
    }

    private func shoes(_ f: Furniture, _ accent: RGB) {
        let (upper, sole) = Self.shoe()
        for (i, side) in [Float(-0.09), 0.09].enumerated() {
            let shoe = Entity()
            shoe.position = [side, 0, Float(i) * 0.03 - 0.015]
            shoe.orientation = turn(side * 1.2, [0, 1, 0])
            f.entity.addChild(shoe)
            kit.form(sole, Palette.white, rough: 0.6, in: shoe)
            kit.form(upper, accent, .fabric, in: shoe)
            for z in [Float(-0.030), -0.006, 0.018] { kit.form(.tube([[-0.026, 0.084 + (z + 0.03) * 0.55, z], [0, 0.096 + (z + 0.03) * 0.55, z - 0.002], [0.026, 0.084 + (z + 0.03) * 0.55, z]], 0.0045, around: 6), Palette.white, in: shoe) }
        }
    }
}
