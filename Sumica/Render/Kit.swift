import CoreGraphics
import Foundation
import Metal
import RealityKit
import SwiftUI
import UIKit
import simd

/// 床の上の長方形（メートル）
struct FloorRect {
    let minX: Float, maxX: Float, minZ: Float, maxZ: Float

    var width: Float { maxX - minX }
    var depth: Float { maxZ - minZ }
    var center: SIMD3<Float> { [(minX + maxX) / 2, 0, (minZ + maxZ) / 2] }

    func point(_ u: Float, _ v: Float, y: Float = 0) -> SIMD3<Float> {
        [minX + width * u, y, minZ + depth * v]
    }

    func contains(_ x: Float, _ z: Float) -> Bool { x >= minX && x <= maxX && z >= minZ && z <= maxZ }

    func uv(of p: SIMD3<Float>) -> SIMD2<Float> {
        [(p.x - minX) / width, (p.z - minZ) / depth]
    }
}

/// 素材。同じ素材なら、どの家具でも同じ手触りに見せる
enum Stuff {
    /// 塗装や樹脂
    case plain
    case wood, fabric, ceramic, metal

    /// 光沢の広がり。小さいほどくっきり映る
    var roughness: Float {
        switch self {
        case .plain: 0.7
        case .wood: 0.62
        case .fabric: 1
        case .ceramic: 0.22
        case .metal: 0.34
        }
    }

    var metallic: Float { self == .metal ? 0.55 : 0 }
    /// うわぐすりの、つやの層
    var clearcoat: Float { self == .ceramic ? 0.6 : 0 }

    /// `every` は、`texture` が一周する長さ（メートル）。無ければ面いっぱいに1枚で貼る
    func material(_ color: RGB, rough: Float? = nil, texture: TextureResource? = nil, every: Float? = nil) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        let pattern: (color: TextureResource?, normal: TextureResource?, size: Float) = switch self {
        case .wood: (Textures.grain, nil, Textures.grainSize)
        case .fabric: (Textures.weave?.color, Textures.weave?.normal, Textures.weaveSize)
        default: (nil, nil, 1)
        }
        material.baseColor = .init(tint: color.uiColor, texture: (texture ?? pattern.color).map(Textures.tiled))
        if texture == nil, let normal = pattern.normal { material.normal = .init(texture: Textures.tiled(normal)) }
        let size = texture == nil ? pattern.size : every ?? 1
        if size != 1 { material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / size)) }
        material.roughness = .init(floatLiteral: rough ?? roughness)
        material.metallic = .init(floatLiteral: metallic)
        if clearcoat > 0 {
            material.clearcoat = .init(floatLiteral: clearcoat)
            material.clearcoatRoughness = 0.12
        }
        return material
    }
}

/// 汚れに応じて色がくすむ部品
final class Part {
    let entity: ModelEntity
    let shape: Solid.Shape
    private var material: PhysicallyBasedMaterial
    private let base: RGB
    private let roughness: Float
    private let stuff: Stuff
    /// 埃のマスクを読む位置（区画内の正規化座標）
    var samples: [SIMD2<Float>] = []
    /// 作りたての材質は、埃も白さもない見た目になっている
    private var applied: Float = 0
    private var appliedClay: Float = 0
    private var appliedFlash: Float = 0
    /// 灯りの傘としての光り。汚れや掃除の光りと同じ材質を使うので、ここでまとめて決める
    private var lamp = (color: Palette.white, level: Float(0))
    private var isLampChanged = false
    private var glowColor: RGB?

    init(entity: ModelEntity, shape: Solid.Shape, material: PhysicallyBasedMaterial, base: RGB, roughness: Float, stuff: Stuff) {
        self.entity = entity
        self.shape = shape
        self.material = material
        self.base = base
        self.roughness = roughness
        self.stuff = stuff
    }

    func light(_ color: RGB, _ level: Float) {
        guard lamp.level != level else { return }
        lamp = (color, level)
        isLampChanged = true
    }

    /// `level` は表示上の汚れ、`clay` は記録対象外の区画を白い模型として見せる度合い
    /// `flash` は綺麗になった瞬間の白い光り
    func apply(level: Float, clay: Float, flash: Float = 0) {
        let isDimmed = abs(level - applied) > 0.004 || abs(clay - appliedClay) > 0.004
        guard isDimmed || isLampChanged || flash != appliedFlash else { return }
        // 材質の書き換えは重いので、変わった所だけにする
        if isLampChanged || flash != appliedFlash {
            let shine = flash * 0.9, lit = lamp.level * 1.6, color = shine > lit ? RGB(0xFFF6DC) : lamp.color
            if glowColor != color { material.emissiveColor = .init(color: color.uiColor) }
            glowColor = color
            material.emissiveIntensity = max(shine, lit)
            appliedFlash = flash
            isLampChanged = false
        }
        if isDimmed {
            applied = level
            appliedClay = clay
            let dusty = base.desaturated(min(1, level * 0.95)).mixed(Palette.dirty, level * 0.58)
            material.baseColor.tint = dusty.mixed(RGB(0xEFEAE1), clay * 0.93).uiColor
            // 埃をかぶると、つやも消える
            let dullness = min(1, max(level * 1.6, clay))
            material.roughness = .init(floatLiteral: roughness + (1 - roughness) * dullness)
            if stuff.metallic > 0 { material.metallic = .init(floatLiteral: stuff.metallic * (1 - dullness)) }
            if stuff.clearcoat > 0 { material.clearcoat = .init(floatLiteral: stuff.clearcoat * (1 - dullness)) }
        }
        entity.model?.materials = [material]
    }
}

/// 埃や小物が乗る水平な面
struct Surface {
    let minX: Float, maxX: Float, minZ: Float, maxZ: Float, y: Float

    func contains(_ x: Float, _ z: Float) -> Bool {
        x >= minX && x <= maxX && z >= minZ && z <= maxZ
    }
}

/// メッシュを使い回しながら部品を組み立てる
final class Kit {
    /// 同じ形は1度だけメッシュにする。間取りの作り直しでは、ここがほとんど当たる
    private var meshes: [Sculpt: MeshResource] = [:]
    private var boxes: [SIMD4<Float>: Sculpt] = [:]
    private var rods: [SIMD3<Float>: Sculpt] = [:]
    private var cones: [SIMD2<Float>: MeshResource] = [:]
    private var shadows: [FurnitureKind: ModelComponent] = [:]
    /// 材質は、1つ作るのに形の計算よりずっと時間がかかる。同じ色と素材なら写して使う
    private var materials: [Paint: PhysicallyBasedMaterial] = [:]

    private struct Paint: Hashable {
        let color: SIMD3<Float>, stuff: Stuff, rough: Float?, texture: ObjectIdentifier?
    }
    private let sphere = MeshResource.generateSphere(radius: 0.5)
    private let cube = MeshResource.generateBox(size: 1)
    private let rod = MeshResource.generateCylinder(height: 1, radius: 0.5)

    /// 台座に入れる名前
    private(set) lazy var namePlate = plate("SUMICA")
    private(set) lazy var garagePlate = plate("GARAGE")

    private func plate(_ name: String) -> MeshResource? {
        var text = AttributedString(name)
        text.uiKit.font = .systemFont(ofSize: 24, weight: .heavy)
        text.uiKit.kern = 3
        var options = MeshResource.ShapeExtrusionOptions()
        options.extrusionMethod = .linear(depth: 2)
        return try? MeshResource(extruding: text, extrusionOptions: options)
    }

    /// 直近の `collect` で作られた部品
    private var collected: [Part] = []
    private var isCollecting = false

    func collect(_ build: () -> Void) -> [Part] {
        collected = []
        isCollecting = true
        build()
        defer {
            collected = []
            isCollecting = false
        }
        return collected
    }

    // MARK: - 形

    func cone(height: Float, radius: Float) -> MeshResource {
        let key = SIMD2(height, radius)
        let mesh = cones[key] ?? .generateCone(height: height, radius: radius)
        cones[key] = mesh
        return mesh
    }

    /// 角の丸い箱。木目や織り目は長いほうの辺に沿う
    @discardableResult
    func box(
        _ size: SIMD3<Float>, _ color: RGB, at position: SIMD3<Float> = .zero, r: Float = 0.02, _ stuff: Stuff = .plain,
        rough: Float? = nil, texture: TextureResource? = nil, turn: simd_quatf? = nil, in parent: Entity
    ) -> ModelEntity {
        // 丸みが見えないほど小さいときは、立方体を伸び縮みさせて済ませる
        if r <= 0.004, stuff != .wood {
            let entity = add(cube, color, at: position, stuff, rough: rough, texture: texture, turn: turn, in: parent)
            entity.scale = size
            return entity
        }
        let radius = min(max(r, 0.002), size.min() / 2 * 0.98)
        let key = SIMD4(size, radius)
        let sculpt = boxes[key] ?? .pad(size, corner: radius, edge: radius)
        boxes[key] = sculpt
        return add(mesh(sculpt), color, at: position, stuff, rough: rough, shape: .box, turn: turn, in: parent)
    }

    /// 縁を少し落とした円柱。縁が立ったままだと、丸い箱と並べたときに作りが粗く見える
    @discardableResult
    func cylinder(
        _ radius: Float, _ height: Float, _ color: RGB, at position: SIMD3<Float> = .zero, r: Float? = nil, _ stuff: Stuff = .plain,
        rough: Float? = nil, turn: simd_quatf? = nil, in parent: Entity
    ) -> ModelEntity {
        if radius < 0.02 || height < 0.008 {
            let entity = add(rod, color, at: position, stuff, rough: rough, shape: .cylinder, turn: turn, in: parent)
            entity.scale = [radius * 2, height, radius * 2]
            return entity
        }
        let round = min(r ?? 0.012, min(radius, height / 2) * 0.9)
        let key = SIMD3(radius, height, round)
        let sculpt = rods[key] ?? .lathe(
            [[0, -height / 2], [radius, -height / 2], [radius, height / 2], [0, height / 2]], round: round,
            around: radius > 0.12 ? 56 : 28, isStanding: height > radius * 2
        )
        rods[key] = sculpt
        return add(mesh(sculpt), color, at: position, stuff, rough: rough, shape: .cylinder, turn: turn, in: parent)
    }

    /// 模様のある床。部屋の広さが変わっても、板やタイルの大きさは変わらない
    @discardableResult
    func floor(
        _ size: SIMD2<Float>, thickness: Float = 0.012, _ color: RGB, _ texture: TextureResource?, every: Float, at position: SIMD3<Float>, rough: Float, in parent: Entity
    ) -> ModelEntity {
        add(mesh(.pad([size.x, thickness, size.y], corner: 0.002, edge: 0.002)), color, at: position, rough: rough, texture: texture, every: every, in: parent)
    }

    /// 計算で作った形を置く
    @discardableResult
    func form(
        _ sculpt: Sculpt, _ color: RGB, at position: SIMD3<Float> = .zero, _ stuff: Stuff = .plain,
        rough: Float? = nil, turn: simd_quatf? = nil, in parent: Entity
    ) -> ModelEntity {
        add(mesh(sculpt), color, at: position, stuff, rough: rough, shape: .sculpt(sculpt), turn: turn, in: parent)
    }

    private func mesh(_ sculpt: Sculpt) -> MeshResource {
        let mesh = meshes[sculpt] ?? sculpt.makeMesh() ?? cube
        meshes[sculpt] = mesh
        return mesh
    }

    /// 家具が床に落とす、やわらかい影。形が同じなら色が違っても使い回す
    func contactShadow(under piece: Furniture) -> ModelEntity? {
        guard !piece.kind.isFlat, let model = shadows[piece.kind] ?? ContactShadow.model(under: piece) else { return nil }
        shadows[piece.kind] = model
        return ContactShadow.entity(model)
    }

    @discardableResult
    func ball(
        _ size: SIMD3<Float>, _ color: RGB, at position: SIMD3<Float> = .zero, _ stuff: Stuff = .plain,
        rough: Float? = nil, turn: simd_quatf? = nil, in parent: Entity
    ) -> ModelEntity {
        let entity = add(sphere, color, at: position, stuff, rough: rough, shape: .ball, turn: turn, in: parent)
        entity.scale = size
        return entity
    }

    /// 平面の輪郭を押し出し、床に寝かせる。上が画面奥（-z）
    @discardableResult
    func slab(
        _ path: Path, thickness: Float, _ color: RGB, at position: SIMD3<Float> = .zero,
        chamfer: Float = 0, rough: Float = 0.9, turn: Float = 0, in parent: Entity
    ) -> ModelEntity {
        let entity = add(
            extrude(path, depth: thickness, chamfer: chamfer), color, at: position, rough: rough,
            turn: simd_quatf(angle: turn, axis: [0, 1, 0]) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0]),
            in: parent
        )
        return entity
    }

    func extrude(_ path: Path, depth: Float, chamfer: Float = 0) -> MeshResource {
        var options = MeshResource.ShapeExtrusionOptions()
        options.extrusionMethod = .linear(depth: depth)
        options.boundaryResolution = .uniformSegmentsPerSpan(segmentCount: 12)
        options.chamferRadius = chamfer
        return (try? MeshResource(extruding: path, extrusionOptions: options)) ?? .generateBox(size: 0.01)
    }

    @discardableResult
    func add(
        _ mesh: MeshResource, _ color: RGB, at position: SIMD3<Float>, _ stuff: Stuff = .plain, rough: Float? = nil,
        texture: TextureResource? = nil, every: Float? = nil, shape: Solid.Shape = .box, turn: simd_quatf? = nil, in parent: Entity
    ) -> ModelEntity {
        let paint = Paint(color: color.v, stuff: stuff, rough: rough, texture: texture.map(ObjectIdentifier.init))
        let material = materials[paint] ?? stuff.material(color, rough: rough, texture: texture, every: every)
        materials[paint] = material
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = position
        if let turn { entity.orientation = turn }
        parent.addChild(entity)
        if isCollecting {
            collected.append(Part(entity: entity, shape: shape, material: material, base: color, roughness: rough ?? stuff.roughness, stuff: stuff))
        }
        return entity
    }

    // MARK: - よく使う組み合わせ

    static func roundedRect(_ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: radius)
    }

    /// 鉢植え。葉は1枚ずつ、付け根から反って先がとがる
    func plant(height: Float, leaves: Int, pot: RGB, seed: String, in parent: Entity, at position: SIMD3<Float>) {
        var random = SeededRandom(seed)
        let root = Entity()
        root.position = position
        parent.addChild(root)
        let tall = height * 0.32, wide = height * 0.17
        // 口のほうが広い鉢。縁を越えて、中の土まで続く
        form(.lathe([
            [0, 0], [wide * 0.74, 0], [wide, tall * 0.86], [wide * 1.08, tall * 0.86], [wide * 1.08, tall], [wide * 0.90, tall], [wide * 0.86, tall * 0.84], [0, tall * 0.84],
        ], round: height * 0.012, around: 36), pot, .ceramic, rough: 0.45, in: root)
        cylinder(wide * 0.87, 0.012, RGB(0x5B4636), at: [0, tall * 0.88, 0], rough: 1, in: root)
        for i in 0..<leaves {
            // 外側の葉ほど大きく倒れる
            let ring = Float(i) / Float(max(leaves - 1, 1)), lean = 0.18 + 0.72 * ring + random.unit() * 0.12
            let length = height * random.range(0.50...0.70) * (1 - 0.18 * ring), width = length * random.range(0.17...0.22)
            let shade = Palette.leaf.mixed(i.isMultiple(of: 3) ? RGB(0x8DBB6B) : Palette.moss, random.unit() * 0.55)
            let turn = simd_quatf(angle: Float(i) * 2.4 + random.unit() * 0.4, axis: [0, 1, 0])
            form(Self.leaf(length: length, width: width, lean: lean), shade, at: [0, tall * 0.88, 0], rough: 0.5, turn: turn, in: root)
        }
    }

    /// 細い柄から広がり、先がとがる葉。`lean` は倒れ具合で、先へいくほど強く反る
    static func leaf(length: Float, width: Float, lean: Float) -> Sculpt {
        var spine: [(p: SIMD2<Float>, angle: Float)] = [([0, 0], lean * 0.55)]
        let count = 24
        for i in 1...count {
            let angle = lean * (0.55 + 0.95 * Float(i) / Float(count)), step = length / Float(count)
            spine.append((spine[i - 1].p + SIMD2(sin(angle), cos(angle)) * step, angle))
        }
        return .cloth(6, 12, thickness: max(0.004, width * 0.05), hem: 0.05) { u, v in
            let i = min(Int(v * Float(count)), count - 1), t = v * Float(count) - Float(i)
            let p = simd_mix(spine[i].p, spine[i + 1].p, SIMD2(repeating: t)), angle = spine[i].angle
            // 柄 → いちばん広い所 → 先
            let blade = Ease.clamp((v - 0.16) / 0.84)
            let half = max(width * 0.05, width * pow(sin(.pi * pow(blade, 0.78)), 0.8)) * (1 - 0.9 * Ease.smooth(0.97, 1, v))
            // 真ん中の筋でくぼませる
            let side = (u * 2 - 1), fold = abs(side) * half * 0.38
            return [p.x - cos(angle) * fold, p.y + sin(angle) * fold, side * half]
        }
    }
}

// MARK: - 手続き的に描くテクスチャ

enum Textures {
    // 部屋を作り直すたびに描かないよう、一度だけ作る
    static let oak = planks(rows: 16, seed: "main")
    static let bathTile = tiles(count: 9)
    static let entranceTile = tiles(count: 6)
    static let terrazzo = makeTerrazzo()
    static let concrete = makeConcrete()

    /// 模様が一周する長さ（メートル）
    static let oakSize: Float = 2.4, grainSize: Float = 0.6, weaveSize: Float = 0.11

    /// 家具の木目。色は塗る側で決めるので、ここでは濃淡だけを持つ。横が木目の向き
    static let grain = pattern(256) { u, v in
        let broad = noise(u, v, 2, 14, 1), fine = noise(u, v, 5, 60, 2), fiber = noise(u, v, 12, 128, 3)
        let dark = 0.13 * Ease.smooth(0.45, 0.95, broad) + 0.07 * fine + 0.05 * fiber
        return SIMD3(1 - dark * 0.8, 1 - dark * 1.05, 1 - dark * 1.3)
    }

    /// 布の織り目。縦糸と横糸が交互に上へ出る
    static let weave: (color: TextureResource?, normal: TextureResource?)? = {
        let size = 256, threads = 16
        func height(_ x: Int, _ y: Int) -> Float {
            let u = Float((x + size) % size) / Float(size) * Float(threads), v = Float((y + size) % size) / Float(size) * Float(threads)
            let isOver = (Int(u) + Int(v)).isMultiple(of: 2)
            let across = (isOver ? v : u).truncatingRemainder(dividingBy: 1) - 0.5, along = (isOver ? u : v).truncatingRemainder(dividingBy: 1) - 0.5
            return (max(0, 1 - across * across * 4)).squareRoot() * (1 - along * along * 1.6)
        }
        let color = pattern(size) { u, v in
            let depth = height(Int(u * Float(size)), Int(v * Float(size)))
            return SIMD3(repeating: 0.90 + 0.07 * depth + 0.03 * noise(u, v, 24, 24, 4))
        }
        let normal = pattern(size, semantic: .normal) { u, v in
            let x = Int(u * Float(size)), y = Int(v * Float(size))
            let slope = SIMD2(height(x - 1, y) - height(x + 1, y), height(x, y + 1) - height(x, y - 1)) * 0.5
            return simd_normalize(SIMD3(slope.x, slope.y, 1)) * 0.5 + 0.5
        }
        return (color, normal)
    }()

    /// 繰り返して貼る。斜めから見ても模様がつぶれないようにする
    static func tiled(_ texture: TextureResource) -> MaterialParameters.Texture {
        let sampler = MTLSamplerDescriptor()
        (sampler.sAddressMode, sampler.tAddressMode) = (.repeat, .repeat)
        (sampler.minFilter, sampler.magFilter, sampler.mipFilter) = (.linear, .linear, .linear)
        sampler.maxAnisotropy = 8
        return .init(texture, sampler: .init(sampler))
    }

    /// 端と端がつながるノイズ。0〜1
    private static func noise(_ u: Float, _ v: Float, _ columns: Int, _ rows: Int, _ seed: UInt32) -> Float {
        func value(_ x: Int, _ y: Int) -> Float {
            var h = UInt32(truncatingIfNeeded: x % columns) &* 374_761_393 &+ UInt32(truncatingIfNeeded: y % rows) &* 668_265_263 &+ seed &* 2_246_822_519
            h = (h ^ (h >> 13)) &* 1_274_126_177
            return Float((h ^ (h >> 16)) & 0xffff) / 65535
        }
        let x = u * Float(columns), y = v * Float(rows), xi = Int(x), yi = Int(y)
        let s = Ease.smooth(0, 1, x - Float(xi)), t = Ease.smooth(0, 1, y - Float(yi))
        let top = value(xi, yi) * (1 - s) + value(xi + 1, yi) * s, bottom = value(xi, yi + 1) * (1 - s) + value(xi + 1, yi + 1) * s
        return top * (1 - t) + bottom * t
    }

    private static func pattern(_ size: Int, semantic: TextureResource.Semantic = .color, _ color: (Float, Float) -> SIMD3<Float>) -> TextureResource? {
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let c = simd_clamp(color(Float(x) / Float(size), Float(y) / Float(size)), .zero, .one) * 255
                for i in 0..<3 { pixels[(y * size + x) * 4 + i] = UInt8(c[i]) }
            }
        }
        guard let image = bitmap(pixels, size, size, alpha: .noneSkipLast) else { return nil }
        return try? TextureResource(image: image, options: .init(semantic: semantic))
    }

    static func bitmap(_ pixels: [UInt8], _ width: Int, _ height: Int, alpha: CGImageAlphaInfo) -> CGImage? {
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    /// 床板。1枚ずつ色と木目をずらし、継ぎ目は細くする
    private static func planks(rows: Int, seed: String) -> TextureResource? {
        let size = 1024
        var random = SeededRandom(seed)
        // 端と端がつながるよう、どの列も合わせてちょうど1周ぶんの板に割る
        let lines: [(ends: [Float], tones: [SIMD3<Float>], shift: Float)] = (0..<rows).map { _ in
            let start = random.unit(), first = random.range(0.38...0.62)
            let tones = (0..<2).map { _ in
                let shade = random.range(0.86...1.0), warm = random.range(-0.025...0.02)
                return SIMD3(shade, shade * (0.985 - max(0, warm)), shade * (0.955 + warm))
            }
            return ([start, first], tones, random.unit())
        }
        return pattern(size) { u, v in
            let row = min(Int(v * Float(rows)), rows - 1), line = lines[row]
            let along = (u - line.ends[0] + 1).truncatingRemainder(dividingBy: 1), across = v * Float(rows) - Float(row)
            let isSecond = along > line.ends[1]
            let grain = noise((u + line.shift).truncatingRemainder(dividingBy: 1), v, 5, rows * 5, 7), fiber = noise(u, v, 16, rows * 22, 8)
            var color = line.tones[isSecond ? 1 : 0] * (1 - 0.13 * Ease.smooth(0.5, 1, grain) - 0.06 * fiber)
            // 継ぎ目から少しだけ面を落とす
            let pixel = Float(rows) / Float(size)
            let side = min(across, 1 - across) / pixel, end = min(along, abs(along - line.ends[1]), 1 - along) * Float(size)
            color *= 1 - 0.34 * (1 - Ease.smooth(0.4, 2.2, min(side, end)))
            return color
        }
    }

    private static func tiles(count: Int) -> TextureResource? {
        image(size: CGSize(width: 512, height: 512)) { context, size in
            context.setFillColor(UIColor(white: 0.84, alpha: 1).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            var random = SeededRandom("tiles")
            let step = size.width / CGFloat(count)
            for y in 0..<count {
                for x in 0..<count {
                    context.setFillColor(UIColor(white: 0.955 + CGFloat(random.unit()) * 0.045, alpha: 1).cgColor)
                    let tile = CGRect(x: CGFloat(x) * step, y: CGFloat(y) * step, width: step, height: step).insetBy(dx: 2.4, dy: 2.4)
                    context.addPath(CGPath(roundedRect: tile, cornerWidth: 5, cornerHeight: 5, transform: nil))
                    context.fillPath()
                }
            }
        }
    }

    /// 目地で区切った、打ちっぱなしの床
    private static func makeConcrete() -> TextureResource? {
        image(size: CGSize(width: 1024, height: 1024)) { context, size in
            context.setFillColor(UIColor(white: 0.95, alpha: 1).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            var random = SeededRandom("concrete")
            for _ in 0..<900 {
                let radius = 6 + CGFloat(random.unit()) * 46, shade = random.unit() > 0.5 ? CGFloat(1) : 0.80
                context.setFillColor(UIColor(white: shade, alpha: 0.05).cgColor)
                context.fillEllipse(in: CGRect(
                    x: CGFloat(random.unit()) * size.width - radius, y: CGFloat(random.unit()) * size.height - radius, width: radius * 2, height: radius * 1.6
                ))
            }
            context.setFillColor(UIColor(white: 0.66, alpha: 1).cgColor)
            for i in 1...2 {
                context.fill(CGRect(x: size.width * CGFloat(i) / 3 - 2, y: 0, width: 4, height: size.height))
                if i == 1 { context.fill(CGRect(x: 0, y: size.height / 2 - 2, width: size.width, height: 5)) }
            }
        }
    }

    private static func makeTerrazzo() -> TextureResource? {
        image(size: CGSize(width: 512, height: 512)) { context, size in
            context.setFillColor(UIColor.white.cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            var random = SeededRandom("terrazzo")
            let chips = [Palette.tomato, Palette.marigold, Palette.teal, Palette.stone]
            for i in 0..<170 {
                let w = 5 + CGFloat(random.unit()) * 12, h = 4 + CGFloat(random.unit()) * 8
                context.saveGState()
                context.translateBy(x: CGFloat(random.unit()) * size.width, y: CGFloat(random.unit()) * size.height)
                context.rotate(by: CGFloat(random.unit()) * .pi)
                context.setFillColor(chips[i % chips.count].uiColor.withAlphaComponent(0.55).cgColor)
                context.fillEllipse(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                context.restoreGState()
            }
        }
    }

    /// 台座の下に落ちるやわらかい影
    static func blob() -> TextureResource? {
        image(size: CGSize(width: 256, height: 256), opaque: false) { context, size in
            let colors = [UIColor(white: 0, alpha: 0.68).cgColor, UIColor(white: 0, alpha: 0.33).cgColor, UIColor(white: 0, alpha: 0).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.5, 1])
            else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size.width / 2, options: [])
        }
    }

    /// 環境光に使う全天の画像
    static func environment(top: RGB, horizon: RGB, ground: RGB) -> CGImage? {
        let size = CGSize(width: 512, height: 256)
        return render(size: size, opaque: true) { context, size in
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [top.uiColor.cgColor, horizon.uiColor.cgColor, ground.uiColor.cgColor] as CFArray,
                locations: [0, 0.5, 1]
            ) else { return }
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    private static func image(size: CGSize, opaque: Bool = true, draw: @escaping (CGContext, CGSize) -> Void) -> TextureResource? {
        guard let image = render(size: size, opaque: opaque, draw: draw) else { return nil }
        return try? TextureResource(image: image, options: .init(semantic: .color))
    }

    private static func render(size: CGSize, opaque: Bool, draw: @escaping (CGContext, CGSize) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext, size) }.cgImage
    }
}
