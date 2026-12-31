import CoreImage
import Foundation
import Metal
import RealityKit
import Testing
@testable import Sumica

/// 猫が部屋の中でどう見えるかを、画面の外に描いて確かめる道具。
/// 見た目を変えたときだけ、書き出す先を `TEST_RUNNER_CAT_ART` に入れて動かす
struct CatArtTests {
    private nonisolated static let folder = ProcessInfo.processInfo.environment["CAT_ART"]

    @Test(.enabled(if: folder != nil))
    func 部屋の猫を書き出す() async throws {
        let folder = URL(fileURLWithPath: try #require(Self.folder)), kit = Kit(), size = SIMD2(402, 874), scale = 3
        let device = try #require(MTLCreateSystemDefaultDevice())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: size.x * scale, height: size.y * scale, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        let texture = try #require(device.makeTexture(descriptor: descriptor)), output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        for (kind, zone) in [(CatKind.grayWhite, AreaKind.bed), (.brownTabby, .floor), (.calico, .desk)] {
            let stage = RoomStage(layout: .initial, kit: kit, catKind: kind), renderer = try RealityRenderer()
            stage.reduceMotion = true
            stage.hour = { 10 }
            stage.dirtiness = { $0 == zone ? 0 : 0.6 }
            stage.setViewSize(CGSize(width: size.x, height: size.y), sidePanel: 0)
            stage.showLive()
            renderer.entities.append(stage.root)
            renderer.activeCamera = stage.camera
            renderer.cameraSettings.antialiasing = .multisample4X
            await stage.cat.prepare()
            for shot in [RoomStage.Shot.overview, .focus(zone), .cat] {
                stage.move(to: shot, animated: false)
                stage.settle()
                for _ in 0..<3 {
                    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                        do { try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in done.resume() }) } catch { done.resume(throwing: error) }
                    }
                }
                let space = try #require(CGColorSpace(name: CGColorSpace.sRGB)), linear = try #require(CGColorSpace(name: CGColorSpace.linearSRGB))
                let image = try #require(CIImage(mtlTexture: texture, options: [.colorSpace: linear])?.oriented(.downMirrored))
                let name = "room-\(kind.rawValue)-\(shot == .overview ? "wide" : shot == .cat ? "cat" : "near").png"
                try CIContext().writePNGRepresentation(of: image, to: folder.appending(path: name), format: .RGBA8, colorSpace: space)
            }
        }
    }

    @Test(.enabled(if: folder != nil))
    func 猫の顔の一覧を書き出す() async throws {
        let folder = URL(fileURLWithPath: try #require(Self.folder)), space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var count = 0
        for await (kind, image) in portraits() {
            count += 1
            try CIContext().writePNGRepresentation(of: CIImage(cgImage: image), to: folder.appending(path: "portrait-\(kind.rawValue).png"), format: .RGBA8, colorSpace: space)
        }
        #expect(count == CatKind.allCases.count)
    }

    private func portraits() -> AsyncStream<(CatKind, CGImage)> {
        AsyncStream { stream in
            Task {
                await CatPortraits.draw(CatKind.allCases) { stream.yield(($0, $1)) }
                stream.finish()
            }
        }
    }
}
