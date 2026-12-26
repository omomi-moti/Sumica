import Testing
import simd
@testable import Sumica

/// 部屋を画面のどこに置くか
struct CameraTests {
    /// 近い角ほど大きく写るので、部屋の中心を見るだけでは左右の余白が揃わない
    @Test(arguments: [Float(-2.4), -0.9, 0, 0.62, 1.7, 3])
    func どの向きから見ても部屋の左右の余白が揃う(yaw: Float) {
        let corners: [SIMD3<Float>] = [[-2, 0, -3.4], [2, 0, -3.4], [2, 0, 3.4], [-2, 0, 3.4], [-2, 2.3, -3.4]]
        let pose = CameraPose(yaw: yaw, pitch: 0.7, distance: 20, fov: 26, target: [0, 0.25, 0], lift: 0.03).centered(on: corners)
        let sides = corners.map { p in
            let local = pose.orientation.inverse.act(p - pose.position)
            return local.x / -local.z
        }
        #expect(abs(sides.min()! + sides.max()!) < 0.001)
        // 横へずらすだけで、高さと向きは変えない
        #expect(abs(pose.target.y - 0.25) < 0.001 && pose.yaw == yaw && pose.distance == 20)
    }
}
