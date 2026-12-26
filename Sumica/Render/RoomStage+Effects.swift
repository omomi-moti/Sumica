import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 気持ちよさの演出。「ポン」、弾ける紙吹雪、灯り、床を走る輪
extension RoomStage {
    func buildSparkleMesh() {
        var star = Path()
        for i in 0..<8 {
            let radius: CGFloat = i.isMultiple(of: 2) ? 0.5 : 0.15
            let angle = CGFloat(i) * .pi / 4
            let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.closeSubpath()
        var petal = Path()
        petal.move(to: CGPoint(x: 0, y: -0.42))
        petal.addQuadCurve(to: CGPoint(x: 0, y: 0.34), control: CGPoint(x: 0.52, y: 0.02))
        petal.addQuadCurve(to: CGPoint(x: 0, y: -0.42), control: CGPoint(x: -0.52, y: 0.02))
        confetti = [
            .star: kit.extrude(star, depth: 0.02),
            .petal: kit.extrude(petal, depth: 0.02),
            .bubble: .generateSphere(radius: 0.30),
            .paper: .generateBox(size: [0.42, 0.28, 0.02]),
        ]
    }

    static func heartMesh(_ kit: Kit) -> MeshResource {
        var heart = Path()
        heart.move(to: CGPoint(x: 0, y: -0.42))
        heart.addCurve(to: CGPoint(x: 0, y: 0.26), control1: CGPoint(x: -0.78, y: 0.10), control2: CGPoint(x: -0.36, y: 0.66))
        heart.addCurve(to: CGPoint(x: 0, y: -0.42), control1: CGPoint(x: 0.36, y: 0.66), control2: CGPoint(x: 0.78, y: 0.10))
        return kit.extrude(heart, depth: 0.06)
    }

    func burst(_ kind: AreaKind, in area: ZoneModel) {
        for flake in flakes where flake.kind == kind { flake.entity.isEnabled = false }
        flakes.removeAll { $0.kind == kind }
        // 床と家具の上でも、少し遅れて光る
        for i in 0..<14 {
            var p = area.rect.point(Float.random(in: 0.04...0.96), Float.random(in: 0.06...0.94))
            p.y = (model.surfaceHeight(p.x, p.z) ?? 0) + Float.random(in: 0.06...0.35)
            addSparkle(at: p, delay: 0.25 + Float(i) * 0.06, size: Float.random(in: 0.14...0.26))
        }
        celebrate(at: ball.center, reach: max(area.rect.width, area.rect.depth) * 0.5 + 0.15, amount: ball.amount)
        ball.clear()
    }

    /// 紙吹雪と灯りと、床を走る輪。`amount` は片付けた量で、多いほど派手になる
    func celebrate(at center: SIMD3<Float>, reach: Float, amount: Float) {
        let confetti = Confetti.allCases.randomElement() ?? .star
        let count = reduceMotion ? 10 : 22 + Int(34 * amount)
        for i in 0..<count {
            let y = 1 - (Float(i) + 0.5) / Float(count) * 1.7, ring = max(0, 1 - y * y).squareRoot(), angle = Float(i) * 2.39996
            let speed = Float.random(in: 1.4...4.2)
            throwConfetti(
                confetti, at: center, velocity: SIMD3(cos(angle) * ring, y * 0.7 + 0.45, sin(angle) * ring) * speed,
                gravity: confetti == .bubble ? -0.5 : 2.2, life: Float.random(in: 1.0...1.9), size: Float.random(in: 0.10...0.22), index: i
            )
        }
        flare.position = center
        shockwave.position = [center.x, 0.06, center.z]
        shockwaveReach = reach
        glow = 1
        if !reduceMotion { punchVelocity = -5 }
        onEvent(.burst)
    }

    /// 埃が取れた家具が、光って跳ねる
    func pop(_ piece: Furniture) {
        piece.flash = 1
        if !piece.kind.isFlat, !reduceMotion { piece.liftVelocity = 2.6 }
        onEvent(.pop(popCount))
        popCount += 1
    }

    func sparkle(at p: SIMD3<Float>, count: Int, spread: Float) {
        for i in 0..<count {
            let angle = Float(i) / Float(count) * 2 * .pi
            addSparkle(at: p + [cos(angle) * spread, 0.1 * sin(angle * 2), sin(angle) * spread], delay: Float(i) * 0.04, size: 0.14)
        }
    }

    private func addSparkle(at p: SIMD3<Float>, delay: Float, size: Float) {
        throwConfetti(.star, at: p, velocity: [0, 0.4, 0], gravity: 0, life: 0.9, size: size, index: Int(delay * 100), delay: delay)
    }

    private func throwConfetti(
        _ confetti: Confetti, at p: SIMD3<Float>, velocity: SIMD3<Float>, gravity: Float, life: Float, size: Float, index: Int, delay: Float = 0
    ) {
        guard let mesh = self.confetti[confetti] else { return }
        // 光る物なので、夜の暗さに合わせてくすませない
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color.tint = confetti.colors[abs(index) % confetti.colors.count].uiColor
        if confetti == .bubble { material.blending = .transparent(opacity: 0.55) }
        add(mesh, material, at: p, velocity: velocity, gravity: gravity, life: life, size: size, delay: delay, spin: confetti == .star ? 1.8 : 5)
    }

    func add(
        _ mesh: MeshResource, _ material: UnlitMaterial, at p: SIMD3<Float>, velocity: SIMD3<Float>, gravity: Float, life: Float, size: Float,
        delay: Float, spin: Float
    ) {
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        entity.position = p
        entity.scale = .zero
        root.addChild(entity)
        sparkles.append(Sparkle(entity: entity, home: p, velocity: velocity, gravity: gravity, life: life, spin: spin, delay: delay, size: size))
    }

    func tickFlakes(_ dt: Float) {
        for i in flakes.indices {
            if flakes[i].delay > 0 { flakes[i].delay -= dt; continue }
            flakes[i].age += dt / flakes[i].duration
            let flake = flakes[i], t = Ease.clamp(flake.age)
            // ふわりと浮いてから、玉へ吸い込まれる
            let pull = Ease.smooth(0.25, 1, t)
            flake.entity.position = simd_mix(flake.from + flake.swing * sin(t * .pi * 0.8), ball.center, SIMD3(repeating: pull * pull))
            flake.entity.orientation *= simd_quatf(angle: dt * 7, axis: simd_normalize([1, 0.4, 0.2]))
            flake.entity.scale = SIMD3(repeating: max(0.01, flake.size * (1 - 0.6 * Ease.smooth(0.6, 1, t))))
            if t >= 1 {
                flake.entity.isEnabled = false
                ball.absorb(flake.share)
            }
        }
        flakes.removeAll { $0.age >= 1 }
    }

    func tickSparkles(_ dt: Float) {
        for i in sparkles.indices {
            if sparkles[i].delay > 0 { sparkles[i].delay -= dt; continue }
            sparkles[i].age += dt / sparkles[i].life
            sparkles[i].velocity *= exp(-dt * 2.4)
            sparkles[i].velocity.y -= sparkles[i].gravity * dt
            sparkles[i].home += sparkles[i].velocity * dt
            let spark = sparkles[i], t = Ease.clamp(spark.age)
            spark.entity.position = spark.home
            spark.entity.scale = SIMD3(repeating: max(0.001, Ease.smooth(0, 0.12, t) * Ease.smooth(1, 0.55, t) * spark.size))
            // 星はこちらを向いたまま、紙や花びらはひらひらと裏返る
            let turn = t * spark.spin
            spark.entity.orientation = rig.pose.orientation * simd_quatf(angle: turn, axis: spark.spin > 2 ? simd_normalize([1, 0.6, 0.5]) : [0, 0, 1])
            if t >= 1 { spark.entity.removeFromParent() }
        }
        sparkles.removeAll { $0.age >= 1 }
    }

    /// 弾けた瞬間の灯りと、床を走る輪
    func tickBurst(_ dt: Float) {
        glow = max(0, glow - dt / 1.5)
        flare.light.intensity = 42_000 * glow * glow * (0.35 + 0.65 * sky.night)
        flare.isEnabled = glow > 0
        shockwave.isEnabled = glow > 0.35 && !reduceMotion
        if shockwave.isEnabled {
            let t = (1 - glow) / 0.65
            let radius = 0.2 + (shockwaveReach - 0.2) * Ease.outCubic(t)
            shockwave.scale = [radius, radius, 1]
            var material = UnlitMaterial(applyPostProcessToneMap: false)
            material.color.tint = RGB(0xFFF3CF).uiColor
            material.blending = .transparent(opacity: .init(floatLiteral: 0.75 * (1 - t)))
            shockwave.model?.materials = [material]
        }
        punchVelocity += (-punch * 60 - punchVelocity * 9) * dt
        punch += punchVelocity * dt
    }
}
