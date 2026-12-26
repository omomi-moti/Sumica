import Foundation
import RealityKit
import SwiftUI
import simd

/// 部屋の隣のガレージ。タブを切り替えると、カメラが横へ移る
extension RoomStage {
    var isInGarage: Bool {
        switch shot {
        case .garage, .bin: true
        default: false
        }
    }

    /// 部屋の大きさに合わせて、重ならない所へ建てる。見慣れた向き（0.62）から見て真横になる
    func placeGarage() {
        let reach = hypot(model.bounds.width, model.bounds.depth) / 2 + hypot(GarageModel.size.x, GarageModel.size.y) / 2 + 1.2
        garage.root.position = [cos(0.62) * reach, 0, -sin(0.62) * reach]
        garageShadow.position = garage.root.position + GarageModel.center + [0, -0.62, 0]
    }

    func garagePose(for shot: Shot) -> CameraPose? {
        let fov: Float = 26, yaw = isInGarage && rig.goal.pitch < 1.4 && hasEnteredGarage ? rig.goal.yaw : nearest(0.62)
        switch shot {
        case .garage:
            let size = GarageModel.size
            let breadth = size.x * cos(0.62) + size.y * sin(0.62) + 0.2
            return CameraPose(
                yaw: yaw, pitch: 0.72, distance: rig.distance(toFitWidth: breadth, height: hypot(size.x, size.y) + 0.5, fov: fov) * currentZoom,
                fov: fov, target: garage.root.position + GarageModel.center + [0, 0.30, 0], lift: 0.13
            )
        case .bin(let kind):
            guard let home = garage.home(of: kind) else { return garagePose(for: .garage) }
            return CameraPose(
                yaw: yaw, pitch: 0.62, distance: rig.distance(toFitWidth: 2.3, height: 4.4, fov: fov) * currentZoom,
                fov: fov, target: garage.root.position + home + [0, 0.45, 0], lift: 0.22
            )
        default: return nil
        }
    }

    func bin(at point: CGPoint) -> TrashKind? {
        let ray = rig.ray(at: point)
        return garage.bin(alongRay: ray.origin, ray.direction)
    }

    /// 出したごみを収集車に積む
    func collect(_ kinds: [TrashKind]) {
        popCount = 0
        onEvent(.begin)
        garage.collect(kinds)
    }

    func handle(_ moment: GarageModel.Moment) {
        switch moment {
        case .loaded(let index, let p):
            popCount = index
            onEvent(.pop(index * 2))
            sparkle(at: p, count: 6, spread: 0.3)
        case .leaving(let p): celebrate(at: p, reach: 2.2, amount: 0.8)
        case .finished: onCollected()
        }
    }

    private func fade(_ shadow: ModelEntity, to opacity: Float) {
        shadow.isEnabled = opacity > 0.001
        if shadow.components[OpacityComponent.self]?.opacity != opacity { shadow.components.set(OpacityComponent(opacity: opacity)) }
    }

    /// 部屋を眺めているだけの間に、0.4秒に1種類ずつ置き場を作っておく
    private func prepareGarage(_ dt: Float) {
        guard isReady, mode == .live, sessionKind == nil, idleTime > 1, Int(idleTime / 0.4) != Int((idleTime - dt) / 0.4) else { return }
        let states = trash()
        garage.prepare(TrashKind.allCases.filter { states[$0] != nil })
    }

    func tickGarage(_ dt: Float) {
        // どちらの建物の近くを見ているか。移る間だけ両方を描く
        let place = garage.root.position
        let share = Ease.clamp(simd_dot(rig.pose.target, place) / simd_length_squared(place))
        // 区画やごみに寄っただけでは、隣の建物を出さない。消すのは移り終えてから
        if isInGarage {
            garage.root.isEnabled = true
            if share >= 0.98 { model.root.isEnabled = false }
        } else {
            model.root.isEnabled = true
            // 部屋を画面の中央に置くために、視点は少し横へずれている。その分の余裕を見る
            if share <= 0.05 { garage.root.isEnabled = false }
        }
        // 影は移る間に入れ替える。急に消すと背景が一瞬明るくなる
        fade(blobShadow, to: 1 - Ease.smooth(0.3, 0.95, share))
        fade(garageShadow, to: garage.root.isEnabled ? Ease.smooth(0.05, 0.7, share) : 0)
        sunFocus = share > 0.5 ? place + GarageModel.center : .zero
        guard garage.root.isEnabled else {
            if !hud.bins.isEmpty { hud.bins = [:] }
            prepareGarage(dt)
            return
        }
        let states = trash()
        garage.arrange(TrashKind.allCases.filter { states[$0] != nil })
        garage.tick(dt, states: states, isCalm: reduceMotion)
        for kind in TrashKind.allCases {
            guard let p = garage.labelPoint(of: kind), let point = rig.project(place + p) else {
                if hud.bins[kind] != nil { hud.bins[kind] = nil }
                continue
            }
            let old = hud.bins[kind] ?? .zero
            if abs(old.x - point.x) + abs(old.y - point.y) > 0.4 { hud.bins[kind] = point }
        }
    }
}
