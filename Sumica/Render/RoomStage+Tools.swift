import Foundation
import RealityKit
import simd

/// 掃除道具の形と持ち替え。拭き方と動かし方は `RoomStage+Cleaning`
extension RoomStage {
    /// スポンジがこする輪の半径。頭が小さい分をこの動きで補い、モップと同じ幅を拭く
    static let scrubRadius: Float = 0.07

    /// 原点は床に触れる所。向きを変える頭は `toolHead`、手前へ倒す柄は `toolBody` に付ける
    func setUpTools() {
        toolBody.addChild(toolHead)
        for tool in CleaningTool.allCases {
            let head = Entity(), handle = Entity()
            toolHead.addChild(head)
            toolBody.addChild(handle)
            switch tool {
            case .mop: buildMop(head, handle)
            case .vacuum: buildVacuum(head, handle)
            case .sponge: buildSponge(head)
            }
            toolParts[tool] = [head, handle]
        }
        hold(tool)
        toolBody.isEnabled = false
    }

    /// 持ち替える。前の道具はその場で消し、新しい道具は次に掃除を始める場所で出す
    func hold(_ next: CleaningTool) {
        if next != tool { toolScale = 0 }
        tool = next
        for (kind, parts) in toolParts { for part in parts { part.isEnabled = kind == next } }
    }

    private static let tilt = simd_quatf(angle: 0.55, axis: [1, 0, 0])
    /// 倒した柄の、付け根からの位置
    private func along(_ distance: Float) -> SIMD3<Float> { Self.tilt.act([0, distance, 0]) + [0, 0.05, 0] }

    private func buildMop(_ head: Entity, _ handle: Entity) {
        let size = MopPath.head, tilt = Self.tilt
        kit.box([size.x, 0.035, size.y], Palette.white, at: [0, 0.018, 0], r: 0.016, rough: 1, in: head)
        kit.box([size.x - 0.04, 0.03, size.y - 0.06], Palette.tomato, at: [0, 0.045, 0], r: 0.014, rough: 0.4, in: head)
        kit.cylinder(0.016, 1.05, Palette.oak, at: along(0.56), rough: 0.5, turn: tilt, in: handle)
        kit.ball([0.05, 0.05, 0.05], Palette.tomato, at: along(1.09), rough: 0.4, in: handle)
    }

    /// コードのないスティック型。小さな画面でも分かるよう、ごみのたまる筒を太く、手元に近く付ける。
    /// 柄はまっすぐに作り、倒す向きは `leanVacuum` で決める
    private func buildVacuum(_ head: Entity, _ handle: Entity) {
        let size = MopPath.head
        kit.box([size.x, 0.05, size.y], Palette.ink, at: [0, 0.027, 0], r: 0.02, rough: 0.5, in: head)
        kit.box([size.x - 0.03, 0.045, size.y - 0.05], Palette.tomato, at: [0, 0.062, 0], r: 0.02, rough: 0.35, in: head)
        handle.position = [0, 0.06, 0]
        kit.cylinder(0.034, 0.12, Palette.ink, at: [0, 0.07, 0], rough: 0.5, in: handle)
        kit.cylinder(0.02, 0.62, Palette.steel, at: [0, 0.40, 0], .metal, in: handle)
        kit.cylinder(0.07, 0.20, Palette.bathTile, at: [0, 0.78, 0], rough: 0.15, in: handle)
        kit.cylinder(0.08, 0.12, Palette.tomato, at: [0, 0.93, 0], r: 0.03, rough: 0.35, in: handle)
        kit.cylinder(0.024, 0.16, Palette.ink, at: [0, 1.05, 0], rough: 0.6, in: handle)
    }

    /// 手前へ倒すと柄の長さが見えないので、画面の横へ倒す。壁に刺さらないよう、部屋の中央の側へ向ける
    func leanVacuum() {
        guard tool == .vacuum, let handle = toolParts[.vacuum]?.last else { return }
        let b = model.bounds
        let inward = SIMD3(b.minX + b.width / 2, 0, b.minZ + b.depth / 2) - toolBody.position
        let side = simd_dot(inward, rig.pose.orientation.act([1, 0, 0]))
        handle.orientation = simd_quatf(angle: -0.6 * max(-1, min(1, side / 0.6)), axis: [0, 0, 1])
    }

    private func buildSponge(_ head: Entity) {
        kit.box([0.28, 0.032, 0.18], Palette.moss, at: [0, 0.016, 0], r: 0.014, rough: 1, in: head)
        kit.box([0.28, 0.075, 0.18], Palette.marigold, at: [0, 0.068, 0], r: 0.026, rough: 1, in: head)
        let bubbles: [(x: Float, z: Float, size: Float)] = [
            (-0.13, 0.08, 0.075), (-0.08, 0.10, 0.05), (0.12, 0.09, 0.06), (0.145, 0.03, 0.045),
            (-0.14, -0.06, 0.05), (0.04, -0.10, 0.065), (0.11, -0.09, 0.045),
        ]
        for bubble in bubbles {
            kit.ball(SIMD3(repeating: bubble.size), Palette.pureWhite, at: [bubble.x, bubble.size * 0.42, bubble.z], rough: 0.15, in: head)
        }
    }
}
