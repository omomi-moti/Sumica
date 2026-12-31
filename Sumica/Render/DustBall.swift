import RealityKit
import simd

/// 拭き取った埃が集まる玉。掃除した量がそのまま大きさになり、最後に弾ける
final class DustBall {
    let entity = Entity()
    /// 集まった量。0〜1
    var amount: Float = 0
    var center: SIMD3<Float> = .zero
    /// 弾ける直前の震えとふくらみ。0〜1
    var tension: Float = 0

    private let body = Entity()
    private var shown: Float = 0
    private var velocity: Float = 0
    private var time: Float = 0
    /// 下から押されて浮いた高さと、その速さ
    private var lift: Float = 0, liftSpeed: Float = 0

    init(kit: Kit) {
        entity.addChild(body)
        kit.ball([0.80, 0.76, 0.80], RGB(0x8F8A82), rough: 1, in: body)
        // 近い色の大きな塊を重ねて、綿ぼこりのようにふわりと見せる
        let shades = [RGB(0x97928A), RGB(0x8B867E), RGB(0xA19C93)]
        for i in 0..<18 {
            let y = 1 - (Float(i) + 0.5) / 9, ring = (1 - y * y).squareRoot(), angle = Float(i) * 2.39996
            let direction = SIMD3(cos(angle) * ring, y * 0.86, sin(angle) * ring)
            let size = 0.36 + 0.16 * abs(sin(Float(i) * 1.7))
            kit.ball([size, size * 0.92, size], shades[i % 3], at: direction * 0.36, rough: 1, in: body)
        }
        entity.isEnabled = false
    }

    /// 体積が量に比例して見えるよう、半径は立方根で増やす
    private var target: Float { amount > 0.001 ? 0.12 + 0.36 * pow(amount, 1 / 3) : 0 }

    func tick(_ dt: Float, beat: Float?, isCalm: Bool) {
        time += dt
        velocity += ((target - shown) * 180 - velocity * 15) * dt
        shown = max(0, shown + velocity * dt)
        entity.isEnabled = shown > 0.02
        guard entity.isEnabled else { return }

        var scale = SIMD3<Float>(repeating: shown * (1 + 0.32 * tension))
        liftSpeed -= (lift * 60 + liftSpeed * 5) * dt
        lift += liftSpeed * dt
        var offset = SIMD3<Float>(0, 0.04 * sin(time * 1.6) + lift, 0)
        if !isCalm {
            if let beat, tension == 0 {
                // 拍で弾む。縮むときは横へ広がる
                let hop = abs(sin(.pi * beat)), squash = 1 + 0.10 * (hop - 0.5)
                offset.y += 0.05 * hop
                scale *= [1 / squash.squareRoot(), squash, 1 / squash.squareRoot()]
            }
            offset += SIMD3(sin(time * 71), sin(time * 83 + 1), sin(time * 97 + 2)) * 0.022 * tension
        }
        entity.position = center + offset
        entity.scale = scale
        body.orientation = simd_quatf(angle: time * (0.35 + 4 * tension), axis: simd_normalize([0.3, 1, 0.1]))
    }

    /// 埃を1つ受け取った。少しふくらんで返す
    func absorb(_ share: Float) {
        amount = min(1, amount + share)
        velocity += 0.10
    }

    /// 玉の下の端。出ていなければ nil
    var bottom: SIMD3<Float>? { shown > 0.15 ? center - [0, shown * 0.8, 0] : nil }

    /// 下から押された
    func bump() {
        liftSpeed += 1.5
        velocity += 0.35
    }

    func clear() {
        (lift, liftSpeed) = (0, 0)
        amount = 0
        tension = 0
        shown = 0
        velocity = 0
        entity.isEnabled = false
    }
}
