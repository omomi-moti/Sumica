import Metal
import RealityKit
import simd

/// 骨で動く体。頂点の移動は GPU で行う。
/// RealityKit の骨とブレンドシェイプでも動くが、肉づきの直しに合わせて面の向きが変わらず、曲げた所の陰影がくずれる
final class PetBody {
    /// 1つの型につき、直しを持てる姿勢の数
    nonisolated static let fitLimit = 8

    /// 型から作った形。同じ動物なら使い回す
    final class Mold {
        let shape: PetShape
        /// 絵を貼るために切り開いた面。描くときの頂点は、こちらの並び
        let opened: PetUnwrap
        /// 頂点ごとの、くぼみの陰。1 で陰がない
        let shade: [Float]
        let queue: any MTLCommandQueue
        fileprivate let tools: Tools
        fileprivate let vertices: any MTLBuffer, fits: any MTLBuffer
        /// 直しを持つ姿勢の、曲がり具合
        private let bends: [[Float]]

        /// 並びは、下の `source` と同じにする
        private nonisolated struct Vertex { var position: SIMD4<Float>, normal: SIMD4<Float>, weights: SIMD4<Float>, bones: SIMD4<Int32> }
        fileprivate nonisolated struct Offset { var move: SIMD4<Float>, tilt: SIMD4<Float> }

        /// 計算だけで決まる部分。時間がかかるので、画面とは別の列で作れるようにする
        nonisolated struct Draft: Sendable {
            let shape: PetShape, opened: PetUnwrap, shade: [Float]
            fileprivate let fits: [Offset], bends: [[Float]]

            init(_ plan: PetPlan) async {
                let shape = PetShape(plan), poses = Array(plan.fits.prefix(PetBody.fitLimit))
                async let opened = PetUnwrap(shape, pixels: PetFur.pixels)
                async let shade = shape.shade()
                // 姿勢ごとの直しは互いに関わらないので、手分けして解く
                let solved = await withTaskGroup(of: (Int, [(move: SIMD3<Float>, tilt: SIMD3<Float>)]).self) { group in
                    for (i, pose) in poses.enumerated() { group.addTask { (i, shape.fit(pose)) } }
                    var solved = poses.map { _ in [(move: SIMD3<Float>, tilt: SIMD3<Float>)]() }
                    for await (i, fit) in group { solved[i] = fit }
                    return solved
                }
                self.shape = shape
                self.opened = await opened
                self.shade = await shade
                let sources = self.opened.sources
                fits = solved.flatMap { fit in sources.map { Offset(move: SIMD4(fit[$0].move, 0), tilt: SIMD4(fit[$0].tilt, 0)) } }
                bends = poses.map { PetFrame($0, plan).bends }
            }
        }

        /// GPU で使う道具。シェーダの組み立ては初めてだと1秒近くかかるので、これも別の列で作る
        fileprivate nonisolated struct Tools: Sendable {
            let queue: any MTLCommandQueue, pipeline: any MTLComputePipelineState, fur: PetFur

            init?() {
                guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
                      let kernel = try? device.makeLibrary(source: Mold.source, options: nil).makeFunction(name: "bend"),
                      let pipeline = try? device.makeComputePipelineState(function: kernel), let fur = PetFur(device) else { return nil }
                (self.queue, self.pipeline, self.fur) = (queue, pipeline, fur)
            }
        }

        static func make(_ plan: PetPlan) async -> Mold? {
            let made = await Task.detached(priority: .userInitiated) {
                async let draft = Draft(plan)
                return (tools: Tools(), draft: await draft)
            }.value
            return made.tools.flatMap { Mold(made.draft, $0) }
        }

        private init?(_ draft: Draft, _ tools: Tools) {
            let shape = draft.shape, device = tools.queue.device
            let vertices: [Vertex] = draft.opened.sources.map { i in
                let position = SIMD4<Float>(shape.positions[i], 1), normal = SIMD4<Float>(shape.normals[i], 0), influence = shape.influences[i]
                return Vertex(position: position, normal: normal, weights: influence.weights, bones: influence.bones)
            }
            guard let vertexBuffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<Vertex>.stride),
                  let fitBuffer = device.makeBuffer(bytes: draft.fits, length: max(draft.fits.count, 1) * MemoryLayout<Offset>.stride) else { return nil }
            (self.shape, opened, shade, bends) = (shape, draft.opened, draft.shade, draft.bends)
            (self.tools, queue, self.vertices, fits) = (tools, tools.queue, vertexBuffer, fitBuffer)
        }

        /// どの姿勢の直しを、どれだけかけるか。いまの曲がり具合に近い姿勢ほど強くかける
        fileprivate func shares(for frame: PetFrame) -> [Float] {
            let now = frame.bends
            var shares: [Float] = bends.map { bend in
                var apart: Float = 0
                for (a, b) in zip(bend, now) { apart += (a - b) * (a - b) }
                return exp(-apart / 0.45)
            }
            let sum = shares.reduce(0.02, +)
            for i in shares.indices { shares[i] /= sum }
            return shares + [Float](repeating: 0, count: PetBody.fitLimit - shares.count)
        }

        /// .metal のファイルにすると、ビルドに Metal の追加の道具が要る。短いので、起動したときに組み立てる
        private nonisolated static let source = """
        #include <metal_stdlib>
        using namespace metal;
        struct Vertex { float4 position, normal, weights; int4 bones; };
        struct Offset { float4 move, tilt; };
        struct Layers { uint count; float first, step; };
        kernel void bend(uint2 at [[thread_position_in_grid]], constant Vertex *vertices [[buffer(0)]], constant Offset *fits [[buffer(1)]],
                         constant float4x4 *bones [[buffer(2)]], constant float *shares [[buffer(3)]], constant Layers &layers [[buffer(4)]],
                         device packed_float3 *out [[buffer(5)]], constant float4 *hairs [[buffer(6)]]) {
            uint i = at.x, count = layers.count;
            Vertex v = vertices[i];
            for (uint k = 0; k < \(PetBody.fitLimit); k++) {
                if (shares[k] <= 0.002) continue;
                Offset fit = fits[k * count + i];
                v.position += fit.move * shares[k];
                v.normal += fit.tilt * shares[k];
            }
            // 毛の層。根もとは立ち、先ほど流れに沿って寝る
            float high = layers.first + layers.step * at.y;
            v.position.xyz += hairs[i].w * high * (normalize(v.normal.xyz) * 0.80 + hairs[i].xyz * (0.25 + 0.75 * high));
            float4 position = 0, normal = 0;
            for (uint k = 0; k < 4; k++) {
                float4x4 bone = bones[v.bones[k]];
                position += v.weights[k] * (bone * v.position);
                normal += v.weights[k] * (bone * v.normal);
            }
            uint k = (at.y * count + i) * 2;
            out[k] = position.xyz;
            out[k + 1] = normalize(normal.xyz);
        }
        """
    }

    /// 毛の層の数
    private static let layers = 12

    let entity = ModelEntity()
    /// 毛の層。影は体だけが落とす
    let fur = ModelEntity()
    let mold: Mold
    /// 毛の層まで描くか。遠くて見えないときは、描く手間を省く
    var isFluffy = true { didSet { if isFluffy != oldValue { fur.isEnabled = isFluffy } } }
    /// 毛の色の絵。まぶたのように、毛とひと続きに見せる部品にも貼る
    var hairColor: TextureResource { picture.color }
    private let skin: LowLevelMesh, coat: LowLevelMesh, picture: PetFur.Picture
    /// 頂点ごとの、毛の向きと長さ
    private var hairs: (any MTLBuffer)?

    init?(_ mold: Mold) {
        self.mold = mold
        guard let skin = Self.mesh(mold, layers: 1), let coat = Self.mesh(mold, layers: Self.layers), let picture = PetFur.Picture(),
              let skinResource = try? MeshResource(from: skin), let coatResource = try? MeshResource(from: coat) else { return nil }
        (self.skin, self.coat, self.picture) = (skin, coat, picture)
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(texture: .init(picture.color))
        material.roughness = 0.95
        material.metallic = 0.0
        entity.model = ModelComponent(mesh: skinResource, materials: [material])
        fur.model = ModelComponent(mesh: coatResource, materials: (0..<Self.layers).map { layer in
            var hair = material
            let high = Float(layer + 1) / Float(Self.layers)
            // 層の高さまで届く毛だけを残す。濃さは残った所で 1 になるので、縁が透けない
            hair.blending = .transparent(opacity: .init(scale: 1 / (high * 0.92), texture: .init(picture.height)))
            hair.opacityThreshold = 0.99
            return hair
        })
        fur.components.set(DynamicLightShadowComponent(castsShadow: false))
        entity.addChild(fur)
    }

    private static func mesh(_ mold: Mold, layers: Int) -> LowLevelMesh? {
        let opened = mold.opened, count = opened.sources.count, each = opened.triangles.count
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = count * layers
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12),
            .init(semantic: .uv0, format: .float2, layoutIndex: 1, offset: 0),
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: 24), .init(bufferIndex: 1, bufferStride: 8)]
        descriptor.indexCapacity = each * layers
        descriptor.indexType = .uint32
        guard let mesh = try? LowLevelMesh(descriptor: descriptor) else { return nil }
        mesh.withUnsafeMutableIndices { bytes in
            let indices = bytes.bindMemory(to: UInt32.self)
            for layer in 0..<layers { for i in 0..<each { indices[layer * each + i] = opened.triangles[i] + UInt32(layer * count) } }
        }
        mesh.withUnsafeMutableBytes(bufferIndex: 1) { bytes in
            let places = bytes.bindMemory(to: SIMD2<Float>.self)
            // 絵は上が 0、座標は下が 0
            for layer in 0..<layers { for i in 0..<count { places[layer * count + i] = [opened.coordinates[i].x, 1 - opened.coordinates[i].y] } }
        }
        // どの姿勢でも収まる大きさ。小さいと、画面の端で消える
        let reach = (mold.shape.positions.map(simd_length).max() ?? 1) * 1.6, bounds = BoundingBox(min: SIMD3(repeating: -reach), max: SIMD3(repeating: reach))
        mesh.parts.replaceAll((0..<layers).map { .init(indexOffset: $0 * each * 4, indexCount: each, topology: .triangle, materialIndex: $0, bounds: bounds) })
        return mesh
    }

    /// 柄を着せる
    func wear(_ look: PetCoat) {
        guard mold.tools.fur.paint(look, on: mold, into: picture) else { return }
        let hairs = mold.opened.sources.map { SIMD4(PetFur.combed(look.hairs[$0].flow, on: mold.shape.normals[$0]), look.hairs[$0].length) }
        self.hairs = mold.queue.device.makeBuffer(bytes: hairs, length: hairs.count * MemoryLayout<SIMD4<Float>>.stride)
    }

    /// `swell` は、息を吸ったときの胴のふくらみ
    func apply(_ frame: PetFrame, swell: Float = 0) {
        guard let hairs, let commands = mold.queue.makeCommandBuffer() else { return }
        var targets = [(skin.replace(bufferIndex: 0, using: commands), 1)]
        if isFluffy { targets.append((coat.replace(bufferIndex: 0, using: commands), Self.layers)) }
        let rest = mold.shape.plan.rest
        guard let encoder = commands.makeComputeCommandEncoder() else { return }
        let bones = rest.indices.map { bone in
            let isTrunk = bone == PetPlan.Bones.loin || bone == PetPlan.Bones.ribs
            let turn = simd_float3x3(frame.turns[bone]) * simd_float3x3(diagonal: [1 + (isTrunk ? swell : 0), 1 + (isTrunk ? swell : 0), 1]), shift = frame.positions[bone] - turn * rest[bone]
            return simd_float4x4(SIMD4(turn.columns.0, 0), SIMD4(turn.columns.1, 0), SIMD4(turn.columns.2, 0), SIMD4(shift, 1))
        }
        let shares = mold.shares(for: frame), count = mold.opened.sources.count
        encoder.setComputePipelineState(mold.tools.pipeline)
        encoder.setBuffer(mold.vertices, offset: 0, index: 0)
        encoder.setBuffer(mold.fits, offset: 0, index: 1)
        encoder.setBytes(bones, length: bones.count * MemoryLayout<simd_float4x4>.stride, index: 2)
        encoder.setBytes(shares, length: shares.count * MemoryLayout<Float>.stride, index: 3)
        encoder.setBuffer(hairs, offset: 0, index: 6)
        for (target, layers) in targets {
            struct Layers { var count: UInt32, first: Float, step: Float }
            var spread = Layers(count: UInt32(count), first: layers == 1 ? 0 : 1 / Float(layers), step: 1 / Float(layers))
            encoder.setBytes(&spread, length: MemoryLayout<Layers>.stride, index: 4)
            encoder.setBuffer(target, offset: 0, index: 5)
            encoder.dispatchThreads(MTLSize(width: count, height: layers, depth: 1), threadsPerThreadgroup: MTLSize(width: mold.tools.pipeline.threadExecutionWidth, height: 1, depth: 1))
        }
        encoder.endEncoding()
        commands.commit()
    }
}
