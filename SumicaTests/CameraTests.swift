import CoreGraphics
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

    /// 横に広い画面では右側にカードを置くので、部屋はカードを除いた範囲に収める
    @Test(arguments: RoomLayout.Preset.allCases, [CGSize(width: 1210, height: 834), CGSize(width: 1133, height: 744), CGSize(width: 1376, height: 1032)])
    func 横向きの部屋はカードに隠れない(preset: RoomLayout.Preset, size: CGSize) throws {
        let panel = SidePanel.width(in: size), stage = RoomStage(layout: preset.layout)
        #expect(panel > 0)
        stage.setViewSize(size, sidePanel: panel)
        for shot in [RoomStage.Shot.overview, .remodel, .plan] {
            stage.move(to: shot, animated: false)
            let b = stage.model.bounds
            let points = try [[b.minX, b.minZ], [b.maxX, b.minZ], [b.minX, b.maxZ], [b.maxX, b.maxZ]].map { try #require(stage.rig.project([$0[0], 0, $0[1]])) }
            #expect(points.allSatisfy { $0.x > 0 && $0.x < size.width - panel && $0.y > 0 && $0.y < size.height }, "\(shot)")
            // 平面図は、左上の見出し（約90pt）より下から始まる
            if shot == .plan { #expect(points.allSatisfy { $0.y > 90 }) }
        }
    }

    @Test func 縦長や細い画面ではカードを下に置く() {
        #expect(SidePanel.width(in: CGSize(width: 393, height: 852)) == 0)
        #expect(SidePanel.width(in: CGSize(width: 834, height: 1210)) == 0)
        #expect(SidePanel.width(in: CGSize(width: 640, height: 600)) == 0)
    }
}
