import CoreGraphics
import Foundation
import ImageIO
import Metal
import RealityKit
import Testing
import UniformTypeIdentifiers
@testable import Sumica

/// 3D の物を、背景の透けた絵に書き出す道具。ウィジェットのごみと、模様替えの一覧の絵に使う
@MainActor
enum ArtStudio {
    /// 余白を落とした絵を返す。縁をなめらかにするため、大きく描いてから半分に縮める
    static func draw(_ root: Entity, yaw: Float, pitch: Float, distance: Float, fov: Float = 20, shadow: Float = 1.2, pixels: Int) async throws -> CGImage {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: pixels, height: pixels, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor)), renderer = try RealityRenderer()
        let bounds = root.visualBounds(relativeTo: nil), sky = Sky.at(hour: 10)

        let camera = PerspectiveCamera(), pose = CameraPose(yaw: yaw, pitch: pitch, distance: distance, fov: fov, target: bounds.center, lift: 0)
        camera.camera.fieldOfViewInDegrees = pose.fov
        camera.position = pose.position
        camera.orientation = pose.orientation
        root.addChild(camera)

        let sun = Entity()
        sun.components.set(DirectionalLightComponent(color: sky.sunColor.uiColor, intensity: sky.sunIntensity))
        sun.components.set(DirectionalLightComponent.Shadow(shadowProjection: .fixed(zNear: 0.1, zFar: 34, orthographicScale: shadow), depthBias: 1.2))
        sun.orientation = simd_quatf(from: [0, 0, 1], to: sky.sunDirection)
        sun.position = sky.sunDirection * 14
        root.addChild(sun)
        let light = try #require(Textures.environment(top: RGB(0xE4F0FA), horizon: RGB(0xF6F1E8), ground: RGB(0xB9AA98)))
        root.components.set(ImageBasedLightComponent(source: .single(try await EnvironmentResource(equirectangular: light)), intensityExponent: sky.ambient))
        root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: root))

        renderer.entities.append(root)
        renderer.activeCamera = camera
        renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        for _ in 0..<3 {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                do { try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in done.resume() }) } catch { done.resume(throwing: error) }
            }
        }

        var bytes = [UInt8](repeating: 0, count: pixels * pixels * 4)
        texture.getBytes(&bytes, bytesPerRow: pixels * 4, from: MTLRegionMake2D(0, 0, pixels, pixels), mipmapLevel: 0)
        // 余白を落とす。並べたときに、大きさと足元をそろえやすい
        let filled = (0..<pixels * pixels).filter { bytes[$0 * 4 + 3] > 8 }
        let left = try #require(filled.map { $0 % pixels }.min()), right = try #require(filled.map { $0 % pixels }.max())
        let top = try #require(filled.first) / pixels, bottom = try #require(filled.last) / pixels
        let context = try #require(CGContext(data: &bytes, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4, space: space, bitmapInfo: info))
        let large = try #require(context.makeImage()?.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)))
        return try resized(large, to: CGSize(width: large.width / 2, height: large.height / 2))
    }

    /// 決まった大きさの正方形へ、縦横比を保って収める
    static func fitted(_ image: CGImage, side: Int, inset: Int) throws -> CGImage {
        let room = CGFloat(side - inset * 2), scale = room / CGFloat(max(image.width, image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        return try resized(image, to: size, canvas: CGSize(width: side, height: side))
    }

    static func write(_ image: CGImage, to folder: String, name: String) throws {
        let url = URL(fileURLWithPath: folder).appending(path: "\(name).png")
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, nil)
        #expect(CGImageDestinationFinalize(file))
    }

    /// アセットカタログの1枚として書き出す。`folder` にはカタログの中のフォルダを渡す
    static func writeAsset(_ image: CGImage, to folder: String, name: String) throws {
        let set = URL(fileURLWithPath: folder).appending(path: "\(name).imageset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        try write(image, to: set.path(percentEncoded: false), name: name)
        let contents = """
        {
          "images" : [
            {
              "filename" : "\(name).png",
              "idiom" : "universal"
            }
          ],
          "info" : {
            "author" : "xcode",
            "version" : 1
          }
        }

        """
        try contents.write(to: set.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    private static func resized(_ image: CGImage, to size: CGSize, canvas: CGSize? = nil) throws -> CGImage {
        let canvas = canvas ?? size
        let context = try #require(CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (canvas.width - size.width) / 2, y: (canvas.height - size.height) / 2, width: size.width, height: size.height))
        return try #require(context.makeImage())
    }
}
