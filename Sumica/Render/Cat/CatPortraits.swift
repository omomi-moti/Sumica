import CoreImage
import Metal
import RealityKit
import UIKit
import simd

/// 猫を選ぶ画面に並べる、10匹の顔。部屋の猫と同じ体を描くので、選んだ柄と食い違わない
enum CatPortraits {
    /// 一辺の画素数。並べる大きさ（72pt）に合わせる
    private static let side = 216
    /// 大きく描いてから縮め、毛先をなめらかに見せる。持っておくのは縮めたほう
    private static let zoom = 2

    /// 1匹ずつ、描けた順に渡す
    static func draw(_ kinds: [CatKind], _ show: (CatKind, CGImage) -> Void) async {
        guard let mold = await CatFigure.mold.value, let figure = CatFigure(mold), let renderer = try? RealityRenderer(),
              let texture = target(side * zoom), let output = try? RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture)),
              let space = CGColorSpace(name: CGColorSpace.sRGB), let linear = CGColorSpace(name: CGColorSpace.linearSRGB) else { return }
        let root = Entity(), images = CIContext()
        root.addChild(figure.entity)
        root.orientation = simd_quatf(angle: 0.42, axis: [0, 1, 0])
        light(root)
        if let sky = Textures.environment(top: RGB(0xE4F0FA), horizon: RGB(0xF6F1E8), ground: RGB(0xB9AA98)), let around = try? await EnvironmentResource(equirectangular: sky) {
            root.components.set(ImageBasedLightComponent(source: .single(around), intensityExponent: 0.1))
            root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: root))
        }
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 16
        let head = root.orientation.act(PetFrame(pose, .cat).place(CatFace.center, on: PetPlan.Bones.head, of: .cat))
        camera.look(at: head - [0, 0.012, 0], from: head + [0, 0.10, 0.92], relativeTo: nil)
        root.addChild(camera, preservingWorldTransform: true)
        renderer.entities.append(root)
        renderer.activeCamera = camera
        // 白い猫も黒い猫も、輪郭が沈まない明るさ
        renderer.cameraSettings.antialiasing = .multisample4X
        renderer.cameraSettings.colorBackground = .color(RGB(0xC9B9A4).uiColor.cgColor)
        let small = CGAffineTransform(scaleX: 1 / CGFloat(zoom), y: 1 / CGFloat(zoom)), frame = CGRect(x: 0, y: 0, width: side, height: side)
        for kind in kinds {
            figure.wear(kind)
            figure.take(pose, smile: 0.25, pupil: 0.68)
            for _ in 0..<2 {
                let isDone: Bool = await withCheckedContinuation { done in
                    do { try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in done.resume(returning: true) }) } catch { done.resume(returning: false) }
                }
                guard isDone, !Task.isCancelled else { return }
            }
            guard let drawn = CIImage(mtlTexture: texture, options: [.colorSpace: linear])?.oriented(.downMirrored),
                  let image = images.createCGImage(drawn.clampedToExtent().transformed(by: small, highQualityDownsample: true), from: frame, format: .RGBA8, colorSpace: space) else { return }
            show(kind, image)
        }
    }

    private static let pose: PetPose = {
        var p = PetPose.sit
        p.ears = .zero
        p.lid = 0
        return p
    }()

    private static func target(_ pixels: Int) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: pixels, height: pixels, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        return MTLCreateSystemDefaultDevice()?.makeTexture(descriptor: descriptor)
    }

    private static func light(_ root: Entity) {
        let sun = Entity()
        sun.components.set(DirectionalLightComponent(color: RGB(0xFFF4E2).uiColor, intensity: 3200))
        sun.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize([0.25, 0.8, 0.75]))
        root.addChild(sun)
    }
}
