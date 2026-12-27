import CoreGraphics
import simd

struct CameraPose: Equatable {
    var yaw: Float
    var pitch: Float
    var distance: Float
    /// 垂直画角（度）
    var fov: Float
    var target: SIMD3<Float>
    /// 被写体を画面の上へずらす量。画面の高さの半分を 1 とする
    var lift: Float
    /// 被写体を画面の左へずらす量。画面の高さの半分を 1 とする
    var shift: Float = 0

    var orientation: simd_quatf {
        simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: -pitch, axis: [1, 0, 0])
    }

    var position: SIMD3<Float> {
        let halfHeight = distance * tan(fov * .pi / 360)
        return target
            + orientation.act([0, 0, 1]) * distance
            - orientation.act([0, 1, 0]) * (halfHeight * lift)
            + orientation.act([1, 0, 0]) * (halfHeight * shift)
    }

    /// 近い側ほど大きく写るので、真ん中を見ても左右の余白は揃わない。`outline` の左右の端が揃う所まで横へずらす
    func centered(on outline: [SIMD3<Float>]) -> CameraPose {
        var pose = self
        let right = orientation.act([1, 0, 0]), back = orientation.act([0, 0, 1])
        for _ in 0..<3 {
            let sides = outline.map { p in
                let offset = p - pose.position
                return simd_dot(offset, right) / -simd_dot(offset, back)
            }
            guard let low = sides.min(), let high = sides.max() else { break }
            pose.target += right * (low + high) / 2 * distance
        }
        return pose
    }
}

/// 視点が迷子にならない軌道カメラ。仰角とズームの範囲を制限し、位置と画角をなめらかに追従させる
struct CameraRig {
    static let pitchRange: ClosedRange<Float> = 0.38...1.25
    static let zoomRange: ClosedRange<Float> = 0.55...1.25

    private(set) var pose: CameraPose
    var goal: CameraPose
    var viewSize = CGSize(width: 393, height: 852)
    /// 横に広い画面で、右側のカードに空ける幅。0 ならカードは下にある
    var sidePanel: CGFloat = 0

    /// 目標に追いつくまでのおよその秒数
    var smoothTime: Float = 0.5

    private var velocity = [Float](repeating: 0, count: 9)
    private var previousFov: Float

    init(pose: CameraPose) {
        self.pose = pose
        goal = pose
        previousFov = pose.fov
    }

    mutating func snap() {
        pose = goal
        previousFov = goal.fov
        velocity = [Float](repeating: 0, count: 9)
    }

    mutating func step(_ dt: Float) {
        pose.yaw = damped(pose.yaw, goal.yaw, 0, dt)
        pose.pitch = damped(pose.pitch, goal.pitch, 1, dt)
        pose.fov = damped(pose.fov, goal.fov, 3, dt)
        pose.target.x = damped(pose.target.x, goal.target.x, 4, dt)
        pose.target.y = damped(pose.target.y, goal.target.y, 5, dt)
        pose.target.z = damped(pose.target.z, goal.target.z, 6, dt)
        pose.lift = damped(pose.lift, goal.lift, 7, dt)
        pose.shift = damped(pose.shift, goal.shift, 8, dt)
        // 画角と距離を同時に変えるとき（平面図との行き来）は、見かけの大きさのほうを補間する
        let extent = damped(
            pose.distance * tan(previousFov * .pi / 360), goal.distance * tan(goal.fov * .pi / 360), 2, dt
        )
        pose.distance = extent / tan(pose.fov * .pi / 360)
        previousFov = pose.fov
    }

    /// 加速と減速のある追従（臨界減衰ばね）
    private mutating func damped(_ value: Float, _ target: Float, _ i: Int, _ dt: Float) -> Float {
        let omega = 2 / max(smoothTime, 0.01)
        let x = omega * dt
        let decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - target
        let temp = (velocity[i] + omega * change) * dt
        velocity[i] = (velocity[i] - omega * temp) * decay
        return target + (change + temp) * decay
    }

    // MARK: - 画面と空間の変換

    private var aspect: Float { Float(viewSize.width / max(viewSize.height, 1)) }

    /// 画面に収めるための距離。`free` は縦で使える割合。下にカードがあるときと、右にあるとき（`wideFree`）で分ける
    func distance(toFitWidth width: Float, height: Float, free: Float = 1, wideFree: Float = 0.86, fov: Float) -> Float {
        let t = tan(fov * .pi / 360)
        let open = Float((viewSize.width - sidePanel) / max(viewSize.height, 1))
        return max(width / 2 / (t * open), height / (sidePanel > 0 ? wideFree : free) / 2 / t)
    }

    /// カードが右にあるときは、カードを除いた範囲の真ん中に映す
    func besidePanel(_ pose: CameraPose, lift: Float) -> CameraPose {
        guard sidePanel > 0 else { return pose }
        var pose = pose
        pose.lift = lift
        pose.shift = Float(sidePanel / viewSize.height)
        return pose
    }

    func ray(at point: CGPoint) -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let t = tan(pose.fov * .pi / 360)
        let x = Float(2 * point.x / viewSize.width - 1) * t * aspect
        let y = Float(1 - 2 * point.y / viewSize.height) * t
        return (pose.position, simd_normalize(pose.orientation.act([x, y, -1])))
    }

    func project(_ world: SIMD3<Float>) -> CGPoint? {
        let local = pose.orientation.inverse.act(world - pose.position)
        guard local.z < -0.01 else { return nil }
        let t = tan(pose.fov * .pi / 360)
        let x = local.x / (-local.z * t * aspect)
        let y = local.y / (-local.z * t)
        return CGPoint(x: CGFloat(x + 1) / 2 * viewSize.width, y: CGFloat(1 - y) / 2 * viewSize.height)
    }
}
