import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 模様替え。家具を選ぶ、動かす、置き直す
extension RoomStage {
    /// 画面の点にある家具。箱に近似して、手前のものを選ぶ
    func item(at point: CGPoint, preferring preferred: UUID? = nil) -> UUID? {
        let ray = rig.ray(at: point)
        var best: (id: UUID, distance: Float)?
        for piece in model.furniture {
            let inverse = piece.facing.inverse
            let origin = inverse.act(ray.origin - piece.home), direction = inverse.act(ray.direction)
            let half = piece.kind.footprint / 2 + 0.03
            let a = (SIMD3(-half.x, 0, -half.y) - origin) / direction
            let b = (SIMD3(half.x, max(piece.kind.height, 0.02), half.y) - origin) / direction
            let near = simd_reduce_max(simd_min(a, b)), far = simd_reduce_min(simd_max(a, b))
            guard near <= far, far > 0 else { continue }
            if piece.id == preferred { return piece.id }
            // 敷物は上に乗った家具より後回しにする
            let distance = near + (piece.kind.isFlat ? 0.4 : 0) + (piece.kind == .entrance ? 0.4 : 0)
            if distance < best?.distance ?? .infinity { best = (piece.id, distance) }
        }
        return best?.id
    }

    func select(_ id: UUID?) {
        selectedItem = id
        guard let id, let piece = model.piece(id) else {
            selectedItem = nil
            ring.isEnabled = false
            return
        }
        let size = piece.kind.footprint + 0.16
        let outline = Kit.roundedRect(CGFloat(size.x), CGFloat(size.y), 0.12).strokedPath(StrokeStyle(lineWidth: 0.045))
        ring.model = ModelComponent(mesh: kit.extrude(outline, depth: 0.012), materials: [UnlitMaterial(color: Palette.warmth.uiColor)])
        ring.isEnabled = true
        placeRing(under: piece)
    }

    private func placeRing(under piece: Furniture) {
        ring.position = SIMD3(piece.entity.position.x, 0.05, piece.entity.position.z)
        ring.orientation = piece.entity.orientation * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
    }

    /// つかんだ高さの平面で動かすと、指と家具がずれない
    func beginMove(_ id: UUID, at point: CGPoint) {
        guard let piece = model.piece(id) else { return }
        let height = min(piece.kind.height, 0.8) * 0.5
        guard let p = floorPoint(at: point, height: height) else { return }
        grab = (id, height, [piece.home.x - p.x, piece.home.z - p.y])
        idleTime = 0
        onEvent(.begin)
    }

    /// つかんだ家具の行き先。部屋の左奥の角を原点にしたメートル
    func moveTarget(at point: CGPoint) -> SIMD2<Float>? {
        guard let grab, let p = floorPoint(at: point, height: grab.height) else { return nil }
        return p + grab.offset - [model.bounds.minX, model.bounds.minZ]
    }

    func endMove() {
        grab = nil
        onEvent(.land)
    }

    private func floorPoint(at point: CGPoint, height: Float) -> SIMD2<Float>? {
        let ray = rig.ray(at: point)
        guard ray.direction.y < -0.01 else { return nil }
        let p = ray.origin + ray.direction * ((height - ray.origin.y) / ray.direction.y)
        return [p.x, p.z]
    }

    /// 家具の画面上の位置。読み上げの要素を重ねるのに使う
    func point(of id: UUID) -> CGPoint? {
        guard let piece = model.piece(id) else { return nil }
        return rig.project(piece.home + [0, piece.kind.height * 0.5, 0])
    }

    /// 家具だけの変更を反映する
    func applyItems(_ layout: RoomLayout) {
        let known = Set(model.furniture.map(\.id))
        model.applyItems(layout)
        for piece in model.furniture where !known.contains(piece.id) {
            // 新しく足した家具は上から落とす
            piece.lift = reduceMotion ? 0 : 1.5
        }
        for (kind, state) in states {
            guard let zone = model.zones[kind] else { continue }
            for grain in state.grains { grains[grain.index].position = restingPosition(of: grain.grain, in: zone) }
        }
    }

    func tickFurniture(_ dt: Float) {
        guard mode == .live else { return }
        groove += (grooveTarget - groove) * (1 - exp(-dt * 2.5))
        let beat = reduceMotion ? nil : beat()
        for (order, piece) in model.furniture.enumerated() {
            if piece.flash > 0 { piece.flash = max(0, piece.flash - dt / 0.38) }
            let target: Float = grab?.id == piece.id && !piece.kind.isFlat ? 0.10 : 0
            piece.liftVelocity += ((target - piece.lift) * 220 - piece.liftVelocity * 19) * dt
            piece.lift += piece.liftVelocity * dt
            if piece.lift < 0 {
                piece.lift = 0
                piece.liftVelocity *= -0.3
            }
            let follow = SIMD3(repeating: 1 - exp(-dt * 24))
            let ground = simd_mix(SIMD3(piece.entity.position.x, piece.home.y, piece.entity.position.z), piece.home, follow)
            piece.entity.position = ground + [0, piece.lift, 0]
            piece.entity.orientation = simd_slerp(piece.entity.orientation, piece.facing, 1 - exp(-dt * 16))
            // 掃除している区画の家具は、曲に合わせてふくらんだり縮んだりする
            var stretch: Float = 1
            if let beat, piece.zone == sessionKind, !piece.kind.isFlat {
                stretch += 0.05 * groove * cos(2 * .pi * (beat + (order.isMultiple(of: 2) ? 0 : 0.5)))
            }
            piece.entity.scale = simd_mix(piece.entity.scale, [1 / stretch.squareRoot(), stretch, 1 / stretch.squareRoot()], SIMD3(repeating: 1 - exp(-dt * 20)))
            piece.groundContact()
        }
        if let selectedItem, let piece = model.piece(selectedItem) { placeRing(under: piece) }
    }
}
