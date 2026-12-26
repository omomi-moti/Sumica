import Metal
import RealityKit
import simd

/// 毎フレームでも書き換えられる絵。`TextureResource.replace(withImage:)` より、ずっと軽い
final class PixelTexture {
    let columns: Int
    let rows: Int
    let resource: TextureResource

    private let texture: LowLevelTexture
    private let queue: any MTLCommandQueue
    /// 描画中の絵を上書きしないよう、3枚を順に使う
    private let buffers: [any MTLBuffer]
    private var index = 0

    /// 転送の都合で、`columns` は 64 の倍数にする
    init?(columns: Int, rows: Int, device: any MTLDevice) {
        var descriptor = LowLevelTexture.Descriptor()
        descriptor.textureType = .type2D
        descriptor.pixelFormat = .rgba8Unorm_srgb
        descriptor.width = columns
        descriptor.height = rows
        descriptor.textureUsage = [.shaderRead]
        let buffers = (0..<3).compactMap { _ in device.makeBuffer(length: columns * rows * 4, options: .storageModeShared) }
        guard let texture = try? LowLevelTexture(descriptor: descriptor), let resource = try? TextureResource(from: texture),
              let queue = device.makeCommandQueue(), buffers.count == 3
        else { return nil }
        (self.columns, self.rows, self.texture, self.resource, self.queue, self.buffers) = (columns, rows, texture, resource, queue, buffers)
    }

    /// `paint` に全画素を書かせて、差し替える
    func update(_ paint: (UnsafeMutablePointer<SIMD4<UInt8>>) -> Void) {
        index = (index + 1) % buffers.count
        let buffer = buffers[index]
        paint(buffer.contents().bindMemory(to: SIMD4<UInt8>.self, capacity: columns * rows))
        guard let commands = queue.makeCommandBuffer() else { return }
        let target = texture.replace(using: commands)
        guard let blit = commands.makeBlitCommandEncoder() else { return }
        blit.copy(
            from: buffer, sourceOffset: 0, sourceBytesPerRow: columns * 4, sourceBytesPerImage: columns * rows * 4,
            sourceSize: MTLSize(width: columns, height: rows, depth: 1),
            to: target, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
        )
        blit.endEncoding()
        commands.commit()
    }
}
