import CoreGraphics
import Foundation
import ImageIO
import Metal
import RealityKit
import Testing
import UniformTypeIdentifiers
@testable import Sumica

/// ウィジェットに載せるごみの絵を、ガレージの 3D から書き出す道具。
/// 形を変えたときだけ、書き出す先を `TEST_RUNNER_TRASH_ART` に入れて動かす
struct TrashArtTests {
    private nonisolated static let folder = ProcessInfo.processInfo.environment["TRASH_ART"]
    /// 縁をなめらかにするため、大きく描いてから半分に縮める
    private let pixels = 1440

    @Test(.enabled(if: folder != nil), arguments: TrashKind.allCases)
    func ごみの絵を書き出す(kind: TrashKind) async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: pixels, height: pixels, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor)), renderer = try RealityRenderer()

        let root = Entity(), props = TrashProps(kit: Kit())
        // 小さくても見分けられる量にする。燃えるごみは、箱から袋が1つのぞくくらい
        let fill: Float = switch kind {
        case .burnable: 0.41
        case .plastic: 0.72
        case .paper: 0.6
        case .bottles, .nonBurnable: 0.98
        }
        for piece in props.container(kind, in: root) { piece.tick(0, fill: fill, snap: true) }
        let bounds = root.visualBounds(relativeTo: nil), sky = Sky.at(hour: 10)

        let camera = PerspectiveCamera(), pose = CameraPose(yaw: 0.62, pitch: 0.50, distance: 6, fov: 20, target: bounds.center, lift: 0)
        camera.camera.fieldOfViewInDegrees = pose.fov
        camera.position = pose.position
        camera.orientation = pose.orientation
        root.addChild(camera)

        let sun = Entity()
        sun.components.set(DirectionalLightComponent(color: sky.sunColor.uiColor, intensity: sky.sunIntensity))
        sun.components.set(DirectionalLightComponent.Shadow(shadowProjection: .fixed(zNear: 0.1, zFar: 34, orthographicScale: 1.2), depthBias: 1.2))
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
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        let context = try #require(CGContext(data: &bytes, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info.rawValue))
        let large = try #require(context.makeImage()?.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)))
        let small = try #require(CGContext(data: nil, width: large.width / 2, height: large.height / 2, bitsPerComponent: 8, bytesPerRow: 0, space: large.colorSpace!, bitmapInfo: info.rawValue))
        small.interpolationQuality = .high
        small.draw(large, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
        let image = try #require(small.makeImage())
        let url = URL(fileURLWithPath: try #require(Self.folder)).appending(path: "trash-\(kind.rawValue).png")
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, nil)
        #expect(CGImageDestinationFinalize(file))
    }
}
