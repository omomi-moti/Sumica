import Foundation
import RealityKit
import simd

/// 猫じゃらし。穂が指を少し遅れて追い、しなって揺れる。指を離すと、その場でひとりでに揺れ続ける
final class CatWand {
    let entity = Entity()
    /// 穂の真ん中
    private(set) var tip = SIMD3<Float>.zero
    private var velocity = SIMD3<Float>.zero
    /// 指の指す所
    var aim = SIMD3<Float>.zero
    /// 指が触れている
    var isHeld = false
    /// 猫が押さえている所
    var pinned: SIMD3<Float>?

    private let tuft = Entity(), stem = ModelEntity()
    private var time: Float = 0, shown: Float = 0

    private static let stemLength: Float = 1.05

    init() { entity.isEnabled = false }

    /// 形を作る。遊ぶまでは要らないので、初めて出すときに作る
    private func build() {
        let stalk = Sculpt.tube([.zero, [0, Self.stemLength * 0.5, -0.02], [0, Self.stemLength, 0]], 0.007, end: 0.011)
        stem.model = ModelComponent(mesh: stalk.makeMesh() ?? .generateBox(size: 0.01), materials: [CatFace.gloss(0.7, RGB(0x8FA65A))])
        entity.addChild(stem)
        let bristles = ModelEntity(mesh: Self.bristles().makeMesh() ?? .generateSphere(radius: 0.04), materials: [CatFace.gloss(1, RGB(0xD9C27A))])
        tuft.addChild(bristles)
        entity.addChild(tuft)
        // 細い毛の影は、ちらつくだけで形が見えない
        for part in [stem, bristles] { part.components.set(DynamicLightShadowComponent(castsShadow: false)) }
    }

    /// 穂。軸のまわりに、先へ向けて寝かせた細い毛を植える
    private static func bristles() -> Sculpt {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], triangles: [UInt32] = []
        let count = 420, length: Float = 0.20
        for i in 0..<count {
            let t = (Float(i) + 0.5) / Float(count), angle = Float(i) * 2.39996
            let out = SIMD3(cos(angle), 0, sin(angle)), side = SIMD3(-sin(angle), 0, cos(angle))
            // 真ん中がふくらみ、両端が細い
            let full = pow(sin(.pi * (0.12 + 0.80 * t)), 0.6), root = SIMD3(0, length * (0.5 - t), 0) + out * 0.012 * full
            let end = root + out * 0.034 * full + SIMD3(0, -0.030 - 0.012 * sin(Float(i) * 7.1), 0), width: Float = 0.0036
            let first = UInt32(positions.count)
            positions += [root + side * width, root - side * width, root + SIMD3(0, width * 2, 0), end]
            normals += [simd_normalize(out + side), simd_normalize(out - side), simd_normalize(out + [0, 1, 0]), simd_normalize(out + [0, 0.4, 0])]
            for face in [[0, 2, 3], [2, 1, 3], [1, 0, 3]] as [[UInt32]] { triangles += face.map { first + $0 } }
        }
        return Sculpt(positions: positions, normals: normals, uvs: positions.map { [$0.x, $0.y] }, triangles: triangles)
    }

    /// `aim` の所に出す
    func take(out aim: SIMD3<Float>) {
        if entity.children.isEmpty { build() }
        (self.aim, tip, velocity, pinned, isHeld) = (aim, aim, .zero, nil, false)
    }

    /// はたかれた
    func bat(_ push: SIMD3<Float>) { velocity += push }

    /// `toward` は、棒を持つ手のほう
    func tick(_ dt: Float, isOut: Bool, toward: SIMD3<Float>, isCalm: Bool) {
        shown += ((isOut ? 1 : 0) - shown) * (1 - exp(-dt * 10))
        entity.isEnabled = shown > 0.02
        guard entity.isEnabled else { return }
        time += dt
        var goal = aim
        if !isHeld, !isCalm {
            // 8の字に揺らし、ときどき小さくはねさせる
            let side = simd_normalize(simd_cross(toward, [0, 1, 0]))
            let across: Float = 0.17 * sin(time * 1.5), beat: Float = sin(time * 3.0)
            goal += side * across + simd_cross(side, [0, 1, 0]) * (0.08 * beat)
            goal.y += 0.05 * max(0, beat)
        }
        let spring: Float = pinned == nil ? 150 : 420, drag: Float = pinned == nil ? 11 : 34
        let pull: SIMD3<Float> = ((pinned ?? goal) - tip) * (spring * dt)
        velocity += pull - velocity * min(drag * dt, 1)
        tip += velocity * dt

        // 穂は動いた向きと逆へなびく
        let up = simd_normalize(toward + [0, 1.2, 0]), trail = simd_clamp(velocity * 0.22, SIMD3(repeating: -0.9), SIMD3(repeating: 0.9))
        let lean = simd_normalize(up + trail + SIMD3(0, 0, 0.0001))
        tuft.position = tip
        tuft.orientation = simd_quatf(from: [0, 1, 0], to: lean)
        tuft.scale = SIMD3(repeating: max(shown, 0.01))
        let base = tip + lean * 0.085
        stem.position = base
        stem.orientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(up + trail * 0.12))
        stem.scale = SIMD3(repeating: max(shown, 0.01))
    }
}
