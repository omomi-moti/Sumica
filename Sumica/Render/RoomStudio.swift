import CoreImage
import Metal
import RealityKit

/// 画面に出さずに、部屋の写真を撮る。ウィジェットでは 3D を描けないので、アプリが先に撮っておく
final class RoomStudio {
    private let stage: RoomStage
    private let renderer: RealityRenderer
    private let texture: any MTLTexture
    private let output: RealityRenderer.CameraOutput
    private let images = CIContext()

    init?(layout: RoomLayout, kit: Kit, catKind: CatKind, tracked: Set<AreaKind>, pixels: Int) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: pixels, height: pixels, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let texture = MTLCreateSystemDefaultDevice()?.makeTexture(descriptor: descriptor), let renderer = try? RealityRenderer(),
              let output = try? RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture)) else { return nil }
        (self.texture, self.renderer, self.output) = (texture, renderer, output)
        stage = RoomStage(layout: layout, kit: kit, catKind: catKind)
        stage.tracked = tracked
        stage.reduceMotion = true
        stage.setViewSize(CGSize(width: 340, height: 340), sidePanel: 0)
        stage.showLive()
        stage.move(to: .photo, animated: false)
        renderer.entities.append(stage.root)
        renderer.activeCamera = stage.camera
    }

    /// JPEG で返す
    func photo(hour: Double, dirtiness: @escaping (AreaKind) -> Double) async -> Data? {
        await stage.cat.prepare()
        stage.hour = { hour }
        stage.dirtiness = dirtiness
        stage.settle()
        do {
            // 埃の絵は別の列で送られるので、1枚目には間に合わないことがある
            for _ in 0..<2 { try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output) }
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                do {
                    try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in done.resume() })
                } catch {
                    done.resume(throwing: error)
                }
            }
        } catch { return nil }
        // 読み出すときに sRGB の変換が外れるので、線形の色として受け取る
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let linear = CGColorSpace(name: CGColorSpace.linearSRGB),
              let image = CIImage(mtlTexture: texture, options: [.colorSpace: linear])?.oriented(.downMirrored) else { return nil }
        return images.jpegRepresentation(of: image, colorSpace: space, options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.88])
    }
}
