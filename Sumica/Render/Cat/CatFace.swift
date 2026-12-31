import CoreGraphics
import Foundation
import Metal
import RealityKit
import simd

/// 猫の顔。目・まぶた・鼻・口・ひげ・耳の毛束は、体の面とは別の部品にして、頭と耳の骨について動かす
final class CatFace {
    /// 頭の中心と、本物からの大きさ。部屋では小さく見えるので、頭は少し大きくする
    nonisolated static let center = SIMD3<Float>(0, 0.252, 0.166), scale: Float = 1.40
    /// 左耳のくぼみ。頭の中心から見た、根もとと先の位置と太さ
    nonisolated static let earHollow = (from: SIMD3<Float>(0.0415, 0.0340, 0.0140), wide: Float(0.0195), to: SIMD3<Float>(0.0575, 0.0590, 0.0060), narrow: Float(0.0055))
    nonisolated static let eye = SIMD3<Float>(0.0262, -0.0040, 0.0322), eyeRadius: Float = 0.0165
    /// 左目の向き。少し外を向く。右目は鏡写し
    private static let gaze = simd_quatf(angle: 0.08, axis: [0, 1, 0]) * simd_quatf(angle: -0.04, axis: [1, 0, 0])

    /// 目の開いた所は外を向いても、ひとみは前を見る
    private static let sight = simd_quatf(angle: -0.03, axis: [0, 1, 0])

    /// 顔の部品の色
    struct Paint {
        let iris: RGB, rim: RGB, nose: RGB
        var whisker = RGB(0xF2EDE4)
        /// 耳の中の毛束
        var tuft = RGB(0xEFE6D8)
    }

    let entity = Entity()
    /// 耳の中の毛束。左・右の順で、耳の骨について動く
    let tufts = [Entity(), Entity()]
    private var painted: [(part: ModelEntity, color: (Paint) -> RGB)] = []
    private var irises: [ModelEntity] = [], sockets: [Entity] = [], shines: [Entity] = []
    /// まぶたの奥の、目の玉
    private var balls: [Entity] = []
    /// ひとみの形。左右の目で同じものを使う。まぶたと一緒に、どちらかが動いたときだけ置き直す
    private let pupil = CatFace.film(rows: 5)
    /// まぶた。毛の絵の場所が左右で違うので、別々に持つ
    private let lids = [CatFace.film(rows: CatFace.lidRows.count - 1, split: 3), CatFace.film(rows: CatFace.lidRows.count - 1, split: 3)]
    private var lidParts: [ModelEntity] = []
    /// 頭の正面の絵での、頭の中心の位置と、右・上へ1進んだときの動き
    private var furAt: (origin: SIMD2<Float>, right: SIMD2<Float>, up: SIMD2<Float>)?
    private var shown = SIMD3<Float>(repeating: -1)

    init() {
        entity.scale = SIMD3(repeating: Self.scale)
        let pupilMesh = pupil.flatMap { try? MeshResource(from: $0) }
        for (index, side) in [Float(1), -1].enumerated() {
            let socket = Entity()
            socket.position = Self.eye * [side, 1, 1]
            socket.orientation = side > 0 ? Self.gaze : simd_quatf(ix: Self.gaze.imag.x, iy: -Self.gaze.imag.y, iz: -Self.gaze.imag.z, r: Self.gaze.real)
            entity.addChild(socket)
            sockets.append(socket)
            let inside = Entity()
            socket.addChild(inside)
            balls.append(inside)
            add(Self.ball, { paint in paint.rim.mixed(RGB(0x000000), 0.4) }, rough: 0.3, size: SIMD3(repeating: 1.84 * Self.eyeRadius), to: inside)
            let iris = ModelEntity(mesh: Self.iris, materials: [Self.gloss(0.12)])
            iris.scale = SIMD3(repeating: Self.eyeRadius)
            iris.orientation = side > 0 ? Self.sight : Self.sight.inverse
            iris.components.set(DynamicLightShadowComponent(castsShadow: false))
            inside.addChild(iris)
            irises.append(iris)
            if let pupilMesh { add(pupilMesh, { _ in RGB(0x101214) }, rough: 0.05, size: SIMD3(repeating: Self.eyeRadius), to: inside).orientation = iris.orientation }
            if let lids = lids[index], let mesh = try? MeshResource(from: lids) {
                let lid = ModelEntity(mesh: mesh, materials: [Self.gloss(0.95), Self.gloss(0.55)])
                lid.scale = SIMD3(repeating: Self.eyeRadius)
                lid.components.set(DynamicLightShadowComponent(castsShadow: false))
                socket.addChild(lid)
                lidParts.append(lid)
            }
            // 窓の映り込み。左右とも同じ側に光る
            var light = UnlitMaterial(applyPostProcessToneMap: false)
            light.color.tint = RGB(0xFFFFFF).uiColor
            for (aim, size) in [(SIMD3<Float>(0.24, 0.40, 0.88), Float(0.0060)), ([-0.24, -0.36, 0.90], 0.0025)] {
                let shine = ModelEntity(mesh: Self.ball, materials: [light]), out = simd_normalize(simd_quatf(angle: -0.08 * side, axis: [0, 1, 0]).act(aim))
                shine.scale = [size, size, 0.0006]
                shines.append(shine)
                shine.position = out * Self.eyeRadius * 1.025
                shine.orientation = simd_quatf(from: [0, 0, 1], to: out)
                shine.components.set(DynamicLightShadowComponent(castsShadow: false))
                inside.addChild(shine)
            }

            add(Self.whiskers(side), { paint in paint.whisker }, rough: 0.5, to: entity)
            add(Self.roots(side), { paint in paint.rim }, rough: 0.9, to: entity)
            // 鼻の穴
            let hole = add(Self.ball, { paint in paint.rim.mixed(paint.nose, 0.15) }, rough: 0.8, size: [0.0026, 0.0015, 0.0020], to: entity)
            hole.position = [0.0031 * side, -0.0122, 0.0612]
            hole.orientation = simd_quatf(angle: -0.55 * side, axis: [0, 0, 1]) * simd_quatf(angle: 0.7 * side, axis: [0, 1, 0])
            tufts[index].scale = entity.scale
            add(Self.tuft(side), { paint in paint.tuft }, rough: 1, to: tufts[index])
        }
        add(Self.nose, { paint in paint.nose }, rough: 0.5, to: entity).position = [0, -0.0106, 0.0584]
        add(Self.mouth, { paint in paint.rim }, rough: 0.9, to: entity)
        look(lid: 0, smile: 0, pupil: 0.5)
    }

    @discardableResult
    private func add(_ mesh: MeshResource, _ color: @escaping (Paint) -> RGB, rough: Float, size: SIMD3<Float> = .one, to parent: Entity) -> ModelEntity {
        let part = ModelEntity(mesh: mesh, materials: [Self.gloss(rough)])
        part.scale = size
        // 小さすぎて、影は見えない
        part.components.set(DynamicLightShadowComponent(castsShadow: false))
        parent.addChild(part)
        painted.append((part, color))
        return part
    }

    func wear(_ paint: Paint) {
        for (part, color) in painted { Self.dye(part) { $0.tint = color(paint).uiColor } }
        for lid in lidParts { Self.dye(lid, at: 1) { $0.tint = paint.rim.uiColor } }
        guard let picture = Self.picture(of: paint.iris, rim: paint.rim) else { return }
        for iris in irises { Self.dye(iris) { $0 = .init(texture: .init(picture)) } }
    }

    /// いまの材質の、色だけを変える。材質から作り直すと、部品の数だけ画面が止まる
    private static func dye(_ part: ModelEntity, at slot: Int = 0, _ change: (inout PhysicallyBasedMaterial.BaseColor) -> Void) {
        guard var material = part.model?.materials[slot] as? PhysicallyBasedMaterial else { return }
        change(&material.baseColor)
        part.model?.materials[slot] = material
    }

    /// 値を初めて入れるたびに、数ミリ秒ずつかかる。使う値をひととおり入れたものを1つだけ作り、写して使う
    private static let plain: PhysicallyBasedMaterial = {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: Palette.pureWhite.uiColor)
        material.roughness = 0.5
        material.metallic = 0.0
        material.faceCulling = .none
        return material
    }()

    /// 顔の部品と、猫じゃらしの材質
    static func gloss(_ rough: Float, _ color: RGB = Palette.pureWhite) -> PhysicallyBasedMaterial {
        var material = plain
        material.baseColor.tint = color.uiColor
        material.roughness = .init(floatLiteral: rough)
        return material
    }

    /// まぶたを、頭の毛の絵へ重ねる。`fur` は体の毛の絵で、下の毛とひと続きに見える
    func fit(to opened: PetUnwrap, _ fur: TextureResource) {
        for lid in lidParts { Self.dye(lid) { $0 = .init(texture: .init(fur)) } }
        func at(_ p: SIMD3<Float>) -> SIMD2<Float>? {
            opened.window(Self.center + p * Self.scale, bone: PetPlan.Bones.head, side: 4).map { [$0.x, 1 - $0.y] }
        }
        guard let origin = at(.zero), let right = at([1, 0, 0]), let up = at([0, 1, 0]) else { return }
        furAt = (origin, right - origin, up - origin)
        let now = shown
        shown = SIMD3(repeating: -1)
        look(lid: now.x, smile: now.y, pupil: now.z)
    }

    /// 骨の動きに合わせる
    func follow(_ frame: PetFrame) {
        let bones = PetPlan.Bones.self
        entity.position = frame.place(Self.center, on: bones.head, of: .cat)
        entity.orientation = frame.turns[bones.head]
        for (tuft, bone) in zip(tufts, [bones.leftEar, bones.rightEar]) {
            tuft.position = frame.place(Self.center, on: bone, of: .cat)
            tuft.orientation = frame.turns[bone]
        }
    }

    // MARK: - 目

    /// `lid` は上のまぶた、`smile` は下のまぶた、`pupil` はひとみの広さ。どれも 0〜1
    func look(lid: Float, smile: Float, pupil width: Float) {
        let next = SIMD3(lid, smile, width)
        guard simd_reduce_max(simd_abs(next - shown)) > 0.008 else { return }
        shown = next
        // 上下のまぶたの、目の中心線からの開き。閉じると、どちらも下向きの弧に重なる
        let line = -0.26 + 0.62 * smile, upper = 0.76 + (line - 0.76) * lid, lower = min(-0.79 + 0.62 * smile, line) * (1 - lid) + line * lid
        /// 目の切れ目。ほとんど丸く、目頭だけが鼻のほうへ小さくとがる
        func slit(_ a: Float) -> SIMD2<Float> {
            let t = cos(a), round: Float = max(1 - pow(abs(t), 2.1), 0), arch: Float = pow(round, 0.58), corner: Float = Ease.smooth(0.72, 1, -t)
            let open: Float = a <= .pi ? upper : lower
            return [0.85 * t - 0.04 * corner, -0.02 * t - 0.03 * corner + arch * open]
        }
        /// どれだけ閉じて、まわりの顔となじんでいるか
        let shut = Ease.smooth(0.20, 0.90, max(lid, smile * 0.8)), deep = 0.80 - 0.46 * shut, ahead = (0.80 - deep) * 0.80
        for (lids, side) in zip(lids, [Float(1), -1]) {
            fill(lids, bent: shut) { turn, row in
                // 右目は鏡写し。拡大率で裏返すと、面の表が逆になって暗く写る
                let a: Float = side > 0 ? turn : (turn <= .pi ? .pi - turn : 3 * .pi - turn)
                let (rim, reach, high) = Self.lidRows[row]
                // 縁の線の外から、頭の毛の下へもぐる丸い端まで。閉じると、外の端は目のまわりの毛の面に着く
                let out = simd_normalize(SIMD2<Float>(cos(a) * 0.5, sin(a) + (a <= .pi ? 0.05 : -0.05))), thick: Float = rim * (0.75 + 0.55 * max(sin(a), 0))
                let line = slit(a) + out * thick, end = SIMD2<Float>(cos(a), sin(a)) * (0.98 + (Self.seatReach - 0.98) * shut)
                let wide = simd_mix(line, end, SIMD2(repeating: reach)), bulge: Float = max(1 - simd_length_squared(wide), 0)
                let step: Float = a / (2 * Float.pi) * Float(Self.around), seat: Float = (Self.seat[Int(step.rounded())] - ahead) / deep
                let round: Float = high + (1.050 - high) * (reach > 0 ? shut : 0)
                let height = bulge.squareRoot() * round
                return SIMD3(wide.x * side * round, wide.y * round, height + (seat - height) * shut * Ease.smooth(0.45, 1, reach))
            }
            // まぶたが動いても、柄は顔に貼り付いたまま、まわりの毛とつながる
            guard let lids, let furAt else { continue }
            lids.withUnsafeMutableBytes(bufferIndex: 0) { points in
                let points = points.bindMemory(to: Float.self)
                lids.withUnsafeMutableBytes(bufferIndex: 1) { places in
                    let places = places.bindMemory(to: SIMD2<Float>.self)
                    for i in places.indices {
                        let p = Self.eye + Self.gaze.act(SIMD3(points[i * 6] * side, points[i * 6 + 1], points[i * 6 + 2]) * Self.eyeRadius)
                        places[i] = furAt.origin + furAt.right * p.x * side + furAt.up * p.y
                    }
                }
            }
        }
        for shine in shines { shine.isEnabled = upper - lower > 0.55 }
        // 目の玉は少し平らにして、目じりまで毛の上へ出す。閉じるほど、前へ出しながら平らにして、まぶたを顔の丸みへなじませる
        for socket in sockets {
            socket.scale.z = deep
            socket.position.z = Self.eye.z + ahead * Self.eyeRadius
        }
        for ball in balls { ball.scale = SIMD3(1, 1, 1) - SIMD3(0.17, 0.17, 0.45) * shut }
        // 細いときは上下のとがった縦長、広いときは丸
        let wide = 0.10 + 0.70 * width, tall = max(wide, 0.52 + 0.02 * width), sharp = 1 - min(1, width * 2)
        fill(pupil) { a, row in
            let r = Float(row) / 5, side = cos(a), x = r * wide * side * (1 - sharp * (1 - abs(side))), y = r * tall * sin(a)
            return SIMD3(x, y, (1 - x * x - y * y).squareRoot()) * 1.018
        }
    }

    /// まぶたの膜の段。切れ目からの黒い線の幅、外の端までの割合、目の玉からの高さ。はじめの3段が黒い線
    private static let lidRows: [(rim: Float, reach: Float, high: Float)] = {
        var rows: [(rim: Float, reach: Float, high: Float)] = [(0, 0, 0.99), (0.01, 0, 1.040), (0.046, 0, 1.050)]
        for i in 0...9 {
            let reach = Float(i) / 9, sink: Float = 0.05 * pow(reach, 6)
            rows.append((0.062, reach, 1.050 - sink))
        }
        return rows
    }()
    private static let around = 40
    /// 閉じたまぶたの外の端。目のくぼみより外にある
    private static let seatReach: Float = 1.14
    /// 目のまわりの毛の面の高さ。回る向きごとに、目の中心から目の半径いくつ分か
    private static let seat: [Float] = {
        let flesh = PetFlesh(.cat)
        return (0...around).map { i in
            let a = Float(i) / Float(around) * 2 * .pi, side = SIMD2(cos(a), sin(a)) * seatReach * 1.050
            var high: Float = 1.4
            for _ in 0..<12 { high -= flesh.distance(center + (eye + gaze.act(SIMD3(side, high) * eyeRadius)) * scale) / (scale * eyeRadius) * 0.8 }
            return high
        }
    }()

    /// 頂点を毎回置き直せる、丸い膜。`split` 段目までと、その外とで材質を分ける
    private static func film(rows: Int, split: Int? = nil) -> LowLevelMesh? {
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = (around + 1) * (rows + 1)
        descriptor.vertexAttributes = [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12)]
        if split != nil { descriptor.vertexAttributes.append(.init(semantic: .uv0, format: .float2, layoutIndex: 1, offset: 0)) }
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: 24)] + (split == nil ? [] : [.init(bufferIndex: 1, bufferStride: 8)])
        descriptor.indexCapacity = around * rows * 6
        descriptor.indexType = .uint32
        guard let mesh = try? LowLevelMesh(descriptor: descriptor) else { return nil }
        mesh.withUnsafeMutableIndices { indices in grid(around, rows).withUnsafeBytes { indices.copyMemory(from: $0) } }
        let bounds = BoundingBox(min: [-1.2, -1.2, -1.2], max: [1.2, 1.2, 1.2]), each = around * 6
        if let split {
            let inner = split - 1
            mesh.parts.replaceAll([
                .init(indexOffset: inner * each * 4, indexCount: (rows - inner) * each, topology: .triangle, materialIndex: 0, bounds: bounds),
                .init(indexOffset: 0, indexCount: inner * each, topology: .triangle, materialIndex: 1, bounds: bounds),
            ])
        } else {
            mesh.parts.replaceAll([.init(indexCount: rows * each, topology: .triangle, bounds: bounds)])
        }
        return mesh
    }

    /// `bent` は、丸い玉の向きから、置いた点の並びの向きへ、面の向きを寄せる割合
    private func fill(_ mesh: LowLevelMesh?, bent: Float = 0, _ point: (Float, Int) -> SIMD3<Float>) {
        guard let mesh else { return }
        let columns = Self.around + 1, rows = mesh.descriptor.vertexCapacity / columns
        let points = (0..<rows).flatMap { row in (0..<columns).map { point(Float($0) / Float(Self.around) * 2 * .pi, row) } }
        func normal(_ row: Int, _ i: Int) -> SIMD3<Float> {
            let round = simd_normalize(points[row * columns + i])
            guard bent > 0 else { return round }
            let out = points[min(row + 1, rows - 1) * columns + i] - points[max(row - 1, 0) * columns + i]
            let along = points[row * columns + (i + 1) % Self.around] - points[row * columns + (i + Self.around - 1) % Self.around]
            let own = simd_cross(out, along)
            return simd_length(own) > 1e-6 ? simd_normalize(simd_mix(round, simd_normalize(own), SIMD3(repeating: bent))) : round
        }
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { bytes in
            let out = bytes.bindMemory(to: Float.self)
            var k = 0
            for row in 0..<rows {
                for i in 0..<columns {
                    let p = points[row * columns + i], normal = normal(row, i)
                    for value in [p.x, p.y, p.z, normal.x, normal.y, normal.z] {
                        out[k] = value
                        k += 1
                    }
                }
            }
        }
    }

    private static let iris = surface(36, 8) { u, v in
        let a = u * 2 * .pi, tilt = v * 1.16
        return SIMD3(cos(a) * sin(tilt), sin(a) * sin(tilt), cos(tilt)) * 1.004
    }

    /// 虹彩。ひとみのまわりは明るく、縁は濃く、上はまぶたの陰になる
    private static func picture(of color: RGB, rim: RGB) -> TextureResource? {
        let size = 128
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                // 横は回る向き、縦は中心から外
                let u = (Float(x) + 0.5) / Float(size), r = 1 - (Float(y) + 0.5) / Float(size), a = u * 2 * .pi
                let fiber = 0.5 + 0.22 * sin(a * 23 + 4 * sin(a * 5)) + 0.28 * sin(a * 41 + 3 * sin(a * 7) + r * 3)
                var shade = color.mixed(RGB(0xF4F0DC), 0.24 * Ease.smooth(0.75, 0.35, r)).mixed(rim, 0.14 * fiber * Ease.smooth(0.25, 0.6, r))
                // 下の縁は、底に光がたまって明るい
                shade = shade.mixed(RGB(0xFFF6DE), 0.42 * Ease.smooth(0.25, 0.70, -r * sin(a)))
                shade = shade.mixed(rim, 0.85 * Ease.smooth(0.64, 0.86, r)).mixed(rim, 0.60 * Ease.smooth(0.05, 0.60, r * sin(a)))
                for i in 0..<3 { pixels[(y * size + x) * 4 + i] = UInt8(Ease.clamp(shade.v[i]) * 255) }
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(
                  width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4, space: space,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return try? TextureResource(image: image, options: .init(semantic: .color))
    }

    // MARK: - 部品の形

    /// `generateSphere` は1つで約6,700枚あり、顔だけで部屋の家具より重くなる。真後ろの1点は面の向きが決まらないので、少し手前で閉じる
    private static let ball = surface(32, 16) { u, v in
        let a = u * 2 * .pi, tilt = v * 3.14
        return SIMD3(cos(a) * sin(tilt), sin(a) * sin(tilt), cos(tilt)) * 0.5
    }

    /// 上が広く、下へすぼまる鼻。真ん中が少しくぼむ
    private static let nose = surface(28, 8) { u, v in
        let a = u * 2 * .pi, r = sin(v * .pi / 2), up = sin(a), width = 0.0055 + 0.0020 * up
        let x = cos(a) * width * r
        return [x, up * (up > 0 ? 0.0028 : 0.0040) * r, 0.0034 * cos(v * .pi / 2) - 0.0007 * exp(-pow(x / 0.0010, 2)) * (up < 0 ? r : 0)]
    }

    /// 鼻の下の筋と、左右へ分かれて細く消える口
    private static let mouth: MeshResource = {
        let lips: [[SIMD3<Float>]] = [Float(1), -1].map { side in
            (0...10).map { i in
                let t = Float(i) / 10
                return [side * t * 0.0092, -0.0212 - 0.0022 * sin(t * .pi) + 0.0010 * t * t, 0.0576 - 0.0034 * t * t]
            }
        }
        return tube(lips + [[[0, -0.0140, 0.0596], [0, -0.0176, 0.0590], [0, -0.0212, 0.0576]]], from: 0.00052, to: 0.00020)
    }()

    /// 口元のふくらみの表面。`row` は上から、`t` は鼻の側から
    private static func pad(_ side: Float, _ row: Float, _ t: Float) -> SIMD3<Float> {
        let x = 0.0092 + 0.0085 * t, y = -0.0145 - 0.0044 * row
        let dx = (x - 0.0098) / 0.0156, dy = (y + 0.0205) / 0.0126
        return [side * x, y, 0.0442 + 0.0134 * max(1 - dx * dx - dy * dy, 0.05).squareRoot()]
    }

    /// 長さも向きもそろえない。根もとが太く、先は消えるほど細い
    private static func whiskers(_ side: Float) -> MeshResource {
        let hairs: [(row: Float, t: Float, out: SIMD3<Float>, sag: Float)] = [
            (0, 0.75, [0.044, 0.010, -0.004], 0.010), (0, 0.25, [0.036, 0.013, 0.006], 0.008),
            (1, 1.00, [0.058, 0.000, -0.010], 0.013), (1, 0.45, [0.050, -0.002, 0.004], 0.014),
            (2, 0.85, [0.050, -0.010, -0.006], 0.012), (2, 0.30, [0.036, -0.012, 0.006], 0.009),
        ]
        var lines: [[SIMD3<Float>]] = hairs.map { hair in
            let root = pad(side, hair.row, hair.t)
            return (0...9).map { i in
                let t = Float(i) / 9
                return root + SIMD3(side, 1, 1) * hair.out * t + SIMD3(0, -hair.sag * t * t, -0.012 * t * t)
            }
        }
        // 目の上の、短い毛
        for (x, lean) in [(Float(0.022), Float(0.004)), (0.027, 0.011)] {
            lines.append((0...6).map { i in
                let t = Float(i) / 6
                return [side * (x + lean * t), 0.0205 + 0.015 * t - 0.003 * t * t, 0.0420 + 0.012 * t - 0.012 * t * t]
            })
        }
        return tube(lines, from: 0.00042, to: 0.00006)
    }

    /// ひげの根もとの、小さな点
    private static func roots(_ side: Float) -> MeshResource {
        let dots: [[SIMD3<Float>]] = [(Float(0), Float(0.25)), (0, 0.75), (1, 0), (1, 0.45), (1, 1), (2, 0.30), (2, 0.85)].map { row, t in
            let p = pad(side, row, t)
            return [p, p + [side * 0.0004, 0, 0.0009]]
        }
        return tube(dots, from: 0.00042, to: 0.00020)
    }

    /// 耳の前の縁から、内側へかぶさる長い毛
    private static func tuft(_ side: Float) -> MeshResource {
        let lines: [[SIMD3<Float>]] = (0..<26).map { i in
            let uneven = sin(Float(i) * 12.9), t = 0.10 + 0.90 * Float(i) / 25 + 0.03 * sin(Float(i) * 7.3)
            let root = simd_mix(SIMD3<Float>(0.0215, 0.0385, 0.0110), [0.0470, 0.0570, 0.0040], SIMD3(repeating: t))
            let out = SIMD3<Float>(0.018 + 0.004 * uneven, 0.002 + 0.007 * sin(Float(i) * 5.1), 0.006) * (1 - 0.55 * t)
            return (0...6).map { k in
                let s = Float(k) / 6
                return (root + out * s - SIMD3(0, 0, 0.008) * s * s) * [side, 1, 1]
            }
        }
        return tube(lines, from: 0.00055, to: 0.00005)
    }

    /// u は回る向き、v は中心から外。表は、外から見て左回りの側
    private static func surface(_ columns: Int, _ rows: Int, _ point: (Float, Float) -> SIMD3<Float>) -> MeshResource {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], places: [SIMD2<Float>] = []
        for j in 0...rows {
            for i in 0...columns {
                let u = Float(i) / Float(columns), v = Float(j) / Float(rows), e: Float = 0.004
                positions.append(point(u, v))
                places.append([u, v])
                let across = point(u + e, max(v, 0.02)) - point(u - e, max(v, 0.02)), out = point(u, v + e) - point(u, max(v - e, 0))
                let normal = simd_cross(out, across)
                normals.append(simd_length(normal) > 0 ? simd_normalize(normal) : [0, 0, 1])
            }
        }
        return mesh(positions, normals, grid(columns, rows), places)
    }

    private static func grid(_ columns: Int, _ rows: Int) -> [UInt32] {
        (0..<rows).flatMap { j in
            (0..<columns).flatMap { i -> [UInt32] in
                let a = UInt32(j * (columns + 1) + i), b = a + UInt32(columns + 1)
                return [a, b, a + 1, a + 1, b, b + 1]
            }
        }
    }

    /// 根もとから先へ細くなる、細い筒の束
    private static func tube(_ lines: [[SIMD3<Float>]], from: Float, to: Float) -> MeshResource {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], triangles: [UInt32] = []
        let around = 5
        for line in lines {
            let first = UInt32(positions.count)
            for i in line.indices {
                let along = simd_normalize(line[min(i + 1, line.count - 1)] - line[max(i - 1, 0)]), t = Float(i) / Float(line.count - 1)
                let side = simd_normalize(simd_cross(along, abs(along.y) < 0.9 ? [0, 1, 0] : [1, 0, 0])), up = simd_cross(side, along)
                for k in 0..<around {
                    let a = Float(k) / Float(around) * 2 * .pi, normal = side * cos(a) + up * sin(a)
                    positions.append(line[i] + normal * (from + (to - from) * t))
                    normals.append(normal)
                }
            }
            for i in 0..<UInt32(line.count - 1) {
                for k in 0..<UInt32(around) {
                    let a = first + i * UInt32(around) + k, b = first + i * UInt32(around) + (k + 1) % UInt32(around)
                    triangles += [a, b, a + UInt32(around), b, b + UInt32(around), a + UInt32(around)]
                }
            }
        }
        return mesh(positions, normals, triangles)
    }

    private static func mesh(_ positions: [SIMD3<Float>], _ normals: [SIMD3<Float>], _ triangles: [UInt32], _ places: [SIMD2<Float>]? = nil) -> MeshResource {
        var descriptor = MeshDescriptor()
        descriptor.positions = .init(positions)
        descriptor.normals = .init(normals)
        if let places { descriptor.textureCoordinates = .init(places) }
        descriptor.primitives = .triangles(triangles)
        return (try? .generate(from: [descriptor])) ?? .generateSphere(radius: 0.001)
    }
}
