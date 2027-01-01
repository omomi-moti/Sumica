import CoreGraphics
import RealityKit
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

    // MARK: - 猫に寄る

    @Test(arguments: RoomLayout.Preset.allCases)
    func 猫に寄ると家具の陰にならない向きから映る(preset: RoomLayout.Preset) {
        let stage = RoomStage(layout: preset.layout)
        stage.setViewSize(CGSize(width: 393, height: 852), sidePanel: 0)
        stage.showLive()
        for kind in stage.model.zones.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            stage.sendCat(to: kind)
            let before = stage.rig.goal.yaw
            stage.move(to: .cat, animated: false)
            #expect(stage.hiddenSpots(yaw: stage.rig.goal.yaw, pitch: stage.rig.goal.pitch) == 0, "\(preset) \(kind)")
            // 離れると、寄る前の向きへ戻る
            stage.move(to: .overview, animated: false)
            #expect(abs(stage.rig.goal.yaw - before) < 0.001, "\(preset) \(kind)")
        }
    }

    @Test func 猫に寄っている間に回した向きは離れても残る() {
        let stage = stage(turnedBy: 0)
        stage.move(to: .cat, animated: false)
        stage.orbit(by: CGSize(width: -100, height: 0))
        let turned = stage.rig.goal.yaw
        stage.endOrbit(velocity: .zero)
        stage.move(to: .overview, animated: false)
        #expect(abs(stage.rig.goal.yaw - turned) < 0.001)
    }

    // MARK: - 部屋とガレージの行き来

    /// 部屋の側で `turn` だけ回してから、ガレージへ移る
    private func stage(turnedBy turn: CGFloat) -> RoomStage {
        let stage = RoomStage(layout: .initial)
        stage.setViewSize(CGSize(width: 393, height: 852), sidePanel: 0)
        stage.showLive()
        stage.orbit(by: CGSize(width: -turn / 0.0075, height: 0))
        stage.rig.snap()
        return stage
    }

    /// 何周か回していても、同じ向きとみなす
    private func isUsualYaw(_ yaw: Float) -> Bool { abs((yaw - 0.62).remainder(dividingBy: 2 * .pi)) < 0.001 }

    @Test(arguments: [CGFloat(0), 0.8, 2, -3, 7])
    func どの向きから移っても同じ向きに着く(turn: CGFloat) {
        let stage = stage(turnedBy: turn)
        stage.move(to: .garage, over: 0.4)
        #expect(isUsualYaw(stage.rig.goal.yaw))
        #expect(abs(stage.rig.goal.yaw - stage.rig.pose.yaw) <= .pi + 0.001)
        stage.rig.snap()
        stage.orbit(by: CGSize(width: 200, height: 0))
        stage.move(to: .overview, over: 0.4)
        #expect(isUsualYaw(stage.rig.goal.yaw))
    }

    @Test func ガレージの中では回した向きを保つ() {
        let stage = stage(turnedBy: 0)
        stage.move(to: .garage, over: 0.4)
        stage.orbit(by: CGSize(width: 200, height: 0))
        let yaw = stage.rig.goal.yaw
        stage.move(to: .garage)
        #expect(stage.rig.goal.yaw == yaw)
    }

    /// 両方を描く間は重い。出てきた側は、画面から外れたら移り終える前に消す
    @Test func 画面から外れた建物はすぐに消える() {
        let stage = stage(turnedBy: 0)
        for (shot, isRoom) in [(RoomStage.Shot.garage, true), (.overview, false)] {
            stage.move(to: shot, over: 0.4)
            let left = isRoom ? stage.model.root : stage.garage.root, next = isRoom ? stage.garage.root : stage.model.root
            stage.tick(1 / 60)
            #expect(left.isEnabled && next.isEnabled)
            var elapsed: Float = 0
            while elapsed < 3, left.isEnabled {
                stage.tick(1 / 60)
                elapsed += 1 / 60
            }
            #expect(elapsed < 0.85)
            #expect(next.isEnabled)
            stage.rig.snap()
            stage.tick(1 / 60)
            #expect(!left.isEnabled && next.isEnabled)
        }
    }

    /// 横に広い画面では、出てきた側が端に残ることがある。小さい部屋でも、着いたら消す
    @Test(arguments: [Float(2.8), 3.4, 6]) func 移り終えたら部屋を消す(side: Float) {
        var layout = RoomLayout.initial
        (layout.width, layout.depth) = (side, side)
        let stage = RoomStage(layout: layout)
        stage.setViewSize(CGSize(width: 1376, height: 1032), sidePanel: 0)
        stage.showLive()
        stage.move(to: .garage, over: 0.4)
        for _ in 0..<120 { stage.tick(1 / 60) }
        #expect(!stage.model.root.isEnabled && stage.garage.root.isEnabled)
    }

    /// 向きがほぼ戻ってから横へ動く。回していなければ、すぐ動き出す
    @Test func 回していたときは向きを戻してから横へ移る() {
        for (turn, isTurned) in [(CGFloat(2), true), (0, false)] {
            let stage = stage(turnedBy: turn), start = stage.rig.pose
            stage.move(to: .garage, over: 0.4)
            let goal = stage.rig.goal, whole = simd_distance(start.target, goal.target)
            var elapsed: Float = 0, movedAt: Float?, arrivedAt: Float?
            while elapsed < 3, arrivedAt == nil {
                stage.rig.step(1 / 60)
                elapsed += 1 / 60
                let pose = stage.rig.pose, moved = simd_distance(pose.target, start.target) / whole
                if movedAt == nil, moved > 0.1 {
                    movedAt = elapsed
                    if isTurned { #expect(abs(goal.yaw - pose.yaw) < abs(goal.yaw - start.yaw) * 0.2) }
                }
                if moved > 0.95, abs(goal.yaw - pose.yaw) < 0.03 { arrivedAt = elapsed }
            }
            #expect(movedAt ?? 9 < (isTurned ? 0.45 : 0.2))
            #expect(arrivedAt ?? 9 < (isTurned ? 1.3 : 1.05))
        }
    }
}
