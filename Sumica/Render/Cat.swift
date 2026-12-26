import RealityKit
import simd

/// 部屋に住む猫。綺麗な場所が好きで、掃除が終わるとそこへ跳ねてきて、しばらくすると眠る。
/// どこにいるかは汚れ度だけで決まり、猫のための記録は持たない
final class Cat {
    let entity = Entity()
    private(set) var isAsleep = false

    private let body = Entity()
    private let torso = Entity()
    private let head = Entity()
    private var lids: [Entity] = []
    private var eyes: [Entity] = []
    private var ears: [Entity] = []
    private var tail: [Entity] = []

    private var spot: SIMD3<Float>?
    private var leap: (from: SIMD3<Float>, to: SIMD3<Float>, t: Float)?
    private var yaw: Float = 0
    private var gaze: Float = 0
    private var sleep: Float = 0
    private var idle: Float = 0
    private var joy: Float = 0
    private var presence: Float = 0
    private var time: Float = 0
    private var squash: Float = 0
    private var squashVelocity: Float = 0

    private static let leapLength: Float = 0.85
    private static let sleepAfter: Float = 9

    init(kit: Kit) {
        let white = RGB(0xFBF7F0), gray = RGB(0x5A6169), pink = RGB(0xF0A9A0), dark = RGB(0x23282E)
        entity.addChild(body)
        body.addChild(torso)
        body.addChild(head)

        // 座った姿。胸は白く、背中に灰色の模様
        kit.ball([0.21, 0.25, 0.27], white, at: [0, 0.125, 0], in: torso)
        kit.ball([0.19, 0.20, 0.23], gray, at: [0, 0.160, -0.045], in: torso)
        for x: Float in [-0.055, 0.055] {
            kit.ball([0.07, 0.055, 0.11], white, at: [x, 0.027, 0.115], in: torso)
            kit.ball([0.10, 0.12, 0.16], gray, at: [x * 1.5, 0.065, -0.03], in: torso)
        }

        head.position = [0, 0.29, 0.06]
        kit.ball([0.205, 0.175, 0.185], white, in: head)
        kit.ball([0.200, 0.135, 0.175], gray, at: [0, 0.036, -0.012], in: head)
        for x: Float in [-1, 1] {
            let ear = Entity()
            ear.position = [x * 0.062, 0.070, -0.005]
            ear.orientation = simd_quatf(angle: -x * 0.30, axis: [0, 0, 1])
            kit.add(kit.cone(height: 0.085, radius: 0.038), gray, at: [0, 0.03, 0], rough: 0.8, in: ear)
            kit.add(kit.cone(height: 0.060, radius: 0.024), pink, at: [0, 0.026, 0.015], rough: 0.8, in: ear)
            head.addChild(ear)
            ears.append(ear)
            eyes.append(kit.ball([0.030, 0.038, 0.014], dark, at: [x * 0.043, 0.002, 0.090], rough: 0.2, in: head))
            // 閉じた目。眠ると、丸い目と入れ替わる
            lids.append(kit.ball([0.036, 0.007, 0.012], dark, at: [x * 0.043, -0.004, 0.090], in: head))
        }
        kit.ball([0.085, 0.050, 0.040], white, at: [0, -0.030, 0.078], in: head)
        kit.ball([0.018, 0.013, 0.012], pink, at: [0, -0.014, 0.099], in: head)

        for i in 0..<7 { tail.append(kit.ball(SIMD3(repeating: 0.055 - 0.003 * Float(i)), i > 4 ? white : gray, in: torso)) }
        entity.isEnabled = false
    }

    /// 次の居場所。近くても一度は跳ねる
    func go(to next: SIMD3<Float>) {
        if let spot, simd_distance(spot, next) < 0.05 { return }
        let isFirst = spot == nil
        spot = next
        wake()
        if isFirst || presence < 0.1 {
            entity.position = next
            leap = nil
        }
    }

    func wake() {
        idle = 0
        isAsleep = false
    }

    /// なでられた
    func pet() {
        wake()
        joy = 1
        squashVelocity = -3.4
    }

    /// `watching` は目で追うもの。掃除中はモップを見る
    func tick(_ dt: Float, isPresent: Bool, camera: SIMD3<Float>, watching: SIMD3<Float>?, isCalm: Bool) {
        presence += ((isPresent && spot != nil ? 1 : 0) - presence) * (1 - exp(-dt * 7))
        entity.isEnabled = presence > 0.03
        guard entity.isEnabled else { return }
        time += dt
        idle += dt
        joy = max(0, joy - dt / 1.6)
        if watching != nil { wake() }

        travel(dt)
        isAsleep = leap == nil && idle > Self.sleepAfter
        sleep += ((isAsleep ? 1 : 0) - sleep) * (1 - exp(-dt * 2.4))

        // 休んでいるときは、こちらへ体を向ける
        var facing = atan2(camera.x - entity.position.x, camera.z - entity.position.z) + 0.35
        if let leap { facing = atan2(leap.to.x - leap.from.x, leap.to.z - leap.from.z) }
        yaw += wrapped(facing - yaw) * (1 - exp(-dt * (leap == nil ? 5 : 16)))
        entity.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])

        var look: Float = 0
        if let watching {
            look = max(-1.1, min(1.1, wrapped(atan2(watching.x - entity.position.x, watching.z - entity.position.z) - yaw)))
        }
        gaze += (look - gaze) * (1 - exp(-dt * 7))
        pose(dt, isCalm: isCalm)
    }

    private func wrapped(_ angle: Float) -> Float { atan2(sin(angle), cos(angle)) }

    private func travel(_ dt: Float) {
        guard let spot else { return }
        if leap == nil {
            let offset = spot - entity.position, distance = hypot(offset.x, offset.z)
            guard distance > 0.02 || abs(offset.y) > 0.02 else { return }
            let next = distance > Self.leapLength ? entity.position + offset / distance * Self.leapLength : spot
            leap = (entity.position, next, 0)
        }
        guard var current = leap else { return }
        current.t += dt / 0.40
        let t = Ease.clamp(current.t)
        var p = simd_mix(current.from, current.to, SIMD3(repeating: t))
        // 家具や仕切りを飛び越える高さ
        p.y = max(p.y, 0) + sin(t * .pi) * 0.52
        entity.position = p
        idle = 0
        if t >= 1 {
            squashVelocity = -3.2
            leap = nil
        } else {
            leap = current
        }
    }

    private func pose(_ dt: Float, isCalm: Bool) {
        squashVelocity += (-squash * 260 - squashVelocity * 16) * dt
        squash += squashVelocity * dt
        let breath = isCalm ? 0 : sin(time * (2.6 - 1.4 * sleep)) * (0.012 + 0.018 * sleep)
        let tall = (1 + squash + breath) * (1 - 0.30 * sleep), wide = 1 / tall.squareRoot()
        let size = presence * 1.12
        body.scale = [size * wide * (1 + 0.10 * sleep), size * tall, size * wide * (1 + 0.10 * sleep)]

        // 眠ると頭を前へ下ろす
        let tilt = joy > 0 ? 0.16 * sin(time * 9) * joy : 0.05 * sin(time * 0.7)
        head.position = simd_mix([0, 0.29, 0.06], [0.05, 0.15, 0.135], SIMD3(repeating: Ease.inOut(sleep)))
        head.orientation = simd_quatf(angle: gaze * (1 - sleep), axis: [0, 1, 0])
            * simd_quatf(angle: 0.30 * sleep, axis: [1, 0, 0])
            * simd_quatf(angle: tilt * (1 - sleep) + 0.35 * sleep, axis: [0, 0, 1])

        // まばたき。うれしいときは目を細める
        let blink = fmod(time, 3.7) < 0.12
        let isClosed = sleep > 0.5 || blink || joy > 0.15
        for eye in eyes { eye.isEnabled = !isClosed }
        for lid in lids { lid.isEnabled = isClosed }
        let twitch: Float = fmod(time, 5.3) < 0.2 ? 0.22 : 0
        ears[1].orientation = simd_quatf(angle: -0.30 - twitch, axis: [0, 0, 1])

        for (i, ball) in tail.enumerated() {
            let t = Float(i) / Float(tail.count - 1)
            // 起きているときは立ててゆらし、眠るときは体に巻く
            let sway = isCalm ? 0 : sin(time * (1.8 + 5 * joy) - t * 1.6) * 0.10 * t
            let up = SIMD3<Float>(sway + 0.02, 0.05 + 0.24 * t, -0.13 - 0.05 * sin(t * .pi))
            let angle = -1.9 + 2.5 * t
            let around = SIMD3<Float>(0.155 * cos(angle), 0.035, 0.165 * sin(angle))
            ball.position = simd_mix(up, around, SIMD3(repeating: Ease.inOut(sleep)))
        }
    }
}
