import Metal
import RealityKit
import simd

/// 毛並み。頂点ごとの柄と毛の流れから、毛の1本ずつが見える絵を GPU で描く。
/// 絵は2枚で、色と、毛の高さ（薄い層を重ねて毛を立てるときに、どの層まで毛があるか）
struct PetCoat {
    /// 色見本
    struct Palette {
        /// 地の色と、腹のほうの薄い色
        var base: RGB, pale: RGB
        /// 縞や斑の色
        var mark: RGB
        var white: RGB
        /// 毛のない所の肌
        var skin = RGB(0xDDB0A6)
        /// 縞や斑の縁のぼけ方
        var blur: Float = 0.10
        /// 1本ずつの毛の、色のばらつき
        var ticking: Float = 0.10
    }

    /// 頂点ごとの塗り方と毛の向き
    nonisolated struct Hair {
        /// 地の色から白へ。0.42 で薄い色になりきり、0.5 から先が白
        var white: Float
        /// 地の色から縞や斑へ。0.5 が境目
        var mark: Float
        /// 毛がなく、肌が見える所ほど 1
        var bare: Float
        /// 毛の長さ（m）
        var length: Float
        /// 毛の流れる向き。面に沿う分だけを使う
        var flow: SIMD3<Float>
        /// くぼみの陰を付けない所ほど 1。目のくぼみのように、別の部品でふさがる所に使う
        var isFilled: Float = 0
    }

    var palette: Palette
    /// `PetShape` の頂点と同じ並び
    var hairs: [Hair]
}

/// `PetCoat` を絵にする
nonisolated final class PetFur: Sendable {
    static let pixels = 1024

    /// 柄の絵。着替えるときは中身だけを書き換える。絵や材質から作り直すと、画面が一瞬止まる
    @MainActor
    struct Picture {
        /// 色と、毛の高さ
        let color: TextureResource, height: TextureResource
        fileprivate let sheets: [LowLevelTexture]

        init?() {
            var levels = 1
            while PetFur.pixels >> levels > 4 { levels += 1 }
            let sheets = [MTLPixelFormat.rgba8Unorm_srgb, .rgba8Unorm].compactMap { format in
                try? LowLevelTexture(descriptor: .init(
                    pixelFormat: format, width: PetFur.pixels, height: PetFur.pixels, mipmapLevelCount: levels, textureUsage: [.shaderRead, .shaderWrite, .pixelFormatView]
                ))
            }
            guard sheets.count == 2, let color = try? TextureResource(from: sheets[0]), let height = try? TextureResource(from: sheets[1]) else { return nil }
            (self.color, self.height, self.sheets) = (color, height, sheets)
        }
    }

    private let pipeline: any MTLRenderPipelineState, spread: any MTLComputePipelineState

    /// 並びは、下の `source` と同じにする
    private struct Spot { var place: SIMD4<Float>, normal: SIMD4<Float>, flow: SIMD4<Float>, tone: SIMD4<Float>, at: SIMD2<Float> }
    private struct Colors { var base: SIMD4<Float>, pale: SIMD4<Float>, mark: SIMD4<Float>, white: SIMD4<Float>, skin: SIMD4<Float>, blur: Float, ticking: Float }

    init?(_ device: any MTLDevice) {
        guard let library = try? device.makeLibrary(source: Self.source, options: nil) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "lay")
        descriptor.fragmentFunction = library.makeFunction(name: "comb")
        descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        descriptor.colorAttachments[1].pixelFormat = .rgba8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor), let kernel = library.makeFunction(name: "spread"),
              let spread = try? device.makeComputePipelineState(function: kernel) else { return nil }
        (self.pipeline, self.spread) = (pipeline, spread)
    }

    /// 描けたら true
    @MainActor
    func paint(_ coat: PetCoat, on mold: PetBody.Mold, into picture: Picture) -> Bool {
        let shape = mold.shape, opened = mold.opened, device = mold.queue.device
        let spots = opened.sources.indices.map { i in
            let source = opened.sources[i], hair = coat.hairs[source], normal = shape.normals[source]
            return Spot(
                place: SIMD4(shape.positions[source], mold.shade[source]), normal: SIMD4(normal, 0), flow: SIMD4(Self.combed(hair.flow, on: normal), hair.length),
                tone: [hair.white, hair.mark, hair.bare, hair.isFilled], at: opened.coordinates[i]
            )
        }
        func four(_ color: RGB) -> SIMD4<Float> { SIMD4(color.v, 1) }
        let palette = coat.palette
        var colors = Colors(
            base: four(palette.base), pale: four(palette.pale), mark: four(palette.mark), white: four(palette.white), skin: four(palette.skin),
            blur: palette.blur, ticking: palette.ticking
        )
        let canvas = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: Self.pixels, height: Self.pixels, mipmapped: false)
        canvas.usage = [.renderTarget, .shaderRead]
        canvas.storageMode = .private
        guard let vertices = device.makeBuffer(bytes: spots, length: spots.count * MemoryLayout<Spot>.stride),
              let indices = device.makeBuffer(bytes: opened.triangles, length: opened.triangles.count * MemoryLayout<UInt32>.stride),
              let rough = device.makeTexture(descriptor: canvas), let roughHeight = device.makeTexture(descriptor: canvas),
              let commands = mold.queue.makeCommandBuffer() else { return false }

        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [rough, roughHeight].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].storeAction = .store
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        }
        guard let painter = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        painter.setRenderPipelineState(pipeline)
        painter.setVertexBuffer(vertices, offset: 0, index: 0)
        painter.setFragmentBytes(&colors, length: MemoryLayout<Colors>.stride, index: 0)
        painter.drawIndexedPrimitives(type: .triangle, indexCount: opened.triangles.count, indexType: .uint32, indexBuffer: indices, indexBufferOffset: 0)
        painter.endEncoding()

        // 縁の外へ色をのばす。縮小したときに、切れ目に線が出ない
        let targets = picture.sheets.map { $0.replace(using: commands) }
        guard let encoder = commands.makeComputeCommandEncoder() else { return false }
        encoder.setComputePipelineState(spread)
        for (from, to) in zip([rough, roughHeight], targets) {
            encoder.setTexture(from, index: 0)
            // sRGB の絵には、値をそのまま書き込む
            encoder.setTexture(to.pixelFormat == .rgba8Unorm ? to : to.makeTextureView(pixelFormat: .rgba8Unorm), index: 1)
            encoder.dispatchThreads(MTLSize(width: Self.pixels, height: Self.pixels, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        }
        encoder.endEncoding()
        guard let shrink = commands.makeBlitCommandEncoder() else { return false }
        for target in targets { shrink.generateMipmaps(for: target) }
        shrink.endEncoding()
        commands.commit()
        return true
    }

    /// 毛の流れを、面に沿わせる
    static func combed(_ flow: SIMD3<Float>, on normal: SIMD3<Float>) -> SIMD3<Float> {
        let along = flow - normal * simd_dot(flow, normal)
        return simd_length(along) > 1e-4 ? simd_normalize(along) : simd_normalize(simd_cross(normal, abs(normal.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]))
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Spot { float4 place, normal, flow, tone; float2 at; };
    struct Colors { float4 base, pale, mark, white, skin; float blur, ticking; };
    struct Point { float4 at [[position]]; float3 place, normal, flow; float shade, length; float4 tone; };

    vertex Point lay(uint i [[vertex_id]], constant Spot *spots [[buffer(0)]]) {
        Spot s = spots[i];
        return { float4(s.at.x * 2 - 1, 1 - s.at.y * 2, 0, 1), s.place.xyz, s.normal.xyz, s.flow.xyz, s.place.w, s.flow.w, s.tone };
    }

    float value(int3 p) {
        uint h = uint(p.x) * 374761393u + uint(p.y) * 668265263u + uint(p.z) * 2147483647u;
        h = (h ^ (h >> 13)) * 1274126177u;
        return float((h ^ (h >> 16)) & 0xffffu) / 65535.0;
    }
    float grain(float3 p) {
        float3 cell = floor(p), t = p - cell;
        t = t * t * (3 - 2 * t);
        int3 c = int3(cell);
        float4 near = float4(value(c), value(c + int3(1, 0, 0)), value(c + int3(0, 1, 0)), value(c + int3(1, 1, 0)));
        float4 far = float4(value(c + int3(0, 0, 1)), value(c + int3(1, 0, 1)), value(c + int3(0, 1, 1)), value(c + int3(1, 1, 1)));
        float4 mixed = mix(near, far, t.z);
        return mix(mix(mixed.x, mixed.y, t.x), mix(mixed.z, mixed.w, t.x), t.y);
    }
    // むらを、毛の流れに沿ってのばす。細い筋が、毛の1本や房に見える
    float combed(float3 p, float3 flow, float fine, float reach) {
        float sum = 0;
        for (int i = -5; i <= 5; i++) sum += grain((p + flow * reach * float(i) / 5) * fine) * (6 - abs(i));
        return saturate((sum / 36 - 0.5) * 2.1 + 0.5);
    }

    struct Sheet { float4 color [[color(0)]]; float4 height [[color(1)]]; };
    fragment Sheet comb(Point in [[stage_in]], constant Colors &c [[buffer(0)]]) {
        float3 p = in.place, normal = normalize(in.normal), flow = normalize(in.flow - normal * dot(in.flow, normal));
        // 流れをところどころ乱す。そろいすぎると、作り物に見える
        float3 across = cross(normal, flow);
        float sway = (grain(p * 34 + 7) - 0.5) * 1.1 + (grain(p * 90 + 3) - 0.5) * 0.5;
        flow = normalize(flow + across * sway);
        float fluff = smoothstep(0.002, 0.009, in.length);
        float strand = combed(p, flow, 760, 0.0045 + 0.004 * fluff), clump = combed(p + 0.31, flow, mix(230.0, 120.0, fluff), 0.012 + 0.010 * fluff);
        float tuft = strand * 0.55 + clump * 0.45;

        // 柄の境目は、毛先の分だけ入り組む
        float white = in.tone.x + (strand - 0.5) * 0.07 + (clump - 0.5) * (0.04 + 0.05 * fluff);
        float mark = in.tone.y + ((strand - 0.5) * 0.30 + (clump - 0.5) * 0.22);
        float deep = smoothstep(0.5 - c.blur, 0.5 + c.blur, mark), light = saturate(white / 0.42);
        float3 own = mix(mix(c.base.rgb, c.pale.rgb, light), mix(c.mark.rgb, c.pale.rgb, light * 0.18), deep);
        float isWhite = smoothstep(0.475, 0.525, white);
        // 1本ずつの濃さの違いと、体の場所ごとのゆるい色むら
        float tick = combed(p + 0.77, flow, 420, 0.004) * 0.6 + combed(p + 0.13, flow, 170, 0.007) * 0.4 - 0.5, wash = grain(p * 16 + 5) - 0.5;
        own *= 1 + tick * c.ticking * 2 + wash * 0.10;
        float3 color = mix(own, c.white.rgb * (1 + tick * 0.05), isWhite);
        // 根もとと房の間は暗く、毛先は明るい
        float depth = mix(0.10, 0.26, fluff);
        color *= 1 - depth + tuft * depth * 1.7;
        // 肌。毛との境目は、短い毛がまばらにかぶる
        float bare = smoothstep(0.40, 0.60, in.tone.z + (strand - 0.5) * 0.35);
        color = mix(color, c.skin.rgb * (0.96 + 0.08 * strand), bare);
        // くぼんだ所の陰。真っ黒にはせず、暖かい色へ寄せる
        color *= mix(float3(0.50, 0.42, 0.40), float3(1), mix(in.shade, 1, max(bare * 0.6, in.tone.w)));

        float height = mix(0.30, 1.0, clump) * mix(0.35, 1.0, strand) * (1 - bare);
        return { float4(saturate(color), 1), float4(float3(height), 1) };
    }

    kernel void spread(uint2 at [[thread_position_in_grid]], texture2d<float, access::read> from [[texture(0)]], texture2d<float, access::write> to [[texture(1)]]) {
        float4 own = from.read(at);
        int2 size = int2(from.get_width(), from.get_height());
        for (int r = 1; r <= 6 && own.a < 0.5; r++) {
            float4 sum = 0;
            for (int dy = -r; dy <= r; dy++) {
                for (int dx = -r; dx <= r; dx++) {
                    if (max(abs(dx), abs(dy)) != r) continue;
                    int2 q = clamp(int2(at) + int2(dx, dy), int2(0), size - 1);
                    sum += from.read(uint2(q));
                }
            }
            if (sum.a > 0) own = sum / sum.a;
        }
        to.write(float4(own.rgb, 1), at);
    }
    """
}
