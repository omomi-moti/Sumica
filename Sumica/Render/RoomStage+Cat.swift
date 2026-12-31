import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 猫の居場所を決める
extension RoomStage {
    /// 猫に触れたら、なでたことにする
    func petCat(at point: CGPoint) -> Bool {
        guard cat.entity.isEnabled, let p = rig.project(cat.entity.position + [0, 0.18, 0]), hypot(p.x - point.x, p.y - point.y) < 34 else { return false }
        petCat()
        return true
    }

    func petCat() {
        cat.pet()
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color.tint = RGB(0xFF8FA0).uiColor
        for i in 0..<3 {
            let side = Float(i - 1)
            add(catHearts, material, at: cat.entity.position + [side * 0.10, 0.42, 0], velocity: [side * 0.25, 0.75, 0], gravity: 0, life: 1.1, size: 0.11, delay: Float(i) * 0.14, spin: 0)
        }
        onEvent(.purr)
    }

    /// いちばん綺麗な区画へ行く。どこも綺麗でなければ、区画の外の床で待つ
    func placeCat() {
        guard mode == .live, !isRemodeling, peek == nil, sessionKind == nil || states[sessionKind!]?.finish != nil else { return }
        let best = model.zones.keys.filter(tracked.contains).min { (states[$0]?.shown ?? 1, $0.rawValue) < (states[$1]?.shown ?? 1, $1.rawValue) }
        let current = catZone.flatMap { states[$0]?.shown } ?? 1
        var next: AreaKind?
        if let best, let shown = states[best]?.shown, shown < 0.35 {
            // 差がわずかなら動かない。行ったり来たりさせない
            next = current < 0.35 && current - shown < 0.12 ? catZone : best
        }
        guard next != catZone || !hasCatSpot else { return }
        catZone = next
        hasCatSpot = true
        cat.go(to: catSpot(in: next))
    }

    func sendCat(to kind: AreaKind) {
        catZone = kind
        hasCatSpot = true
        cat.go(to: catSpot(in: kind))
    }

    /// 布団やソファがあればその上、無ければ家具とぶつからず、手前に見える床
    private func catSpot(in kind: AreaKind?) -> SIMD3<Float> {
        if let kind, let soft = model.furniture.first(where: { $0.zone == kind && $0.kind.family.spec.catSits }),
           let seat = soft.surfaces.max(by: { $0.maxZ < $1.maxZ }) {
            // 手前の端に寄せて座る。小さなソファでも、座る面からはみ出さない
            let p = soft.home + soft.facing.act([min(max(0.12, seat.minX + 0.15), seat.maxX - 0.15), 0, min(0.25, seat.maxZ - 0.05)])
            if let y = model.surfaceHeight(p.x, p.z) { return [p.x, y, p.z] }
        }
        let rect = kind.flatMap { model.zones[$0]?.rect } ?? model.bounds
        var best = rect.center, bestScore = -Float.infinity
        for i in 1..<12 {
            for j in 1..<12 {
                let p = rect.point(Float(i) / 12, Float(j) / 12)
                if kind == nil, model.zones.values.contains(where: { $0.rect.contains(p.x, p.z) }) { continue }
                // 手前の仕切りは体を隠すので、奥の壁より大きく離す
                let edge = min(p.x - rect.minX, (rect.maxX - p.x) * 0.55, p.z - rect.minZ, (rect.maxZ - p.z) * 0.55)
                let gap = model.furniture.reduce(edge) { nearest, piece in
                    guard !piece.kind.isFlat else { return nearest }
                    let q = simd_abs(piece.local(p.x, p.z)) - piece.kind.footprint / 2
                    return min(nearest, max(q.x, q.y))
                }
                // 体が入る広さがあれば十分。あとは家具の陰にならない手前側を選ぶ
                let score = min(gap, 0.26) + 0.12 * Float(i + j) / 12
                if score > bestScore { (best, bestScore) = (p, score) }
            }
        }
        return [best.x, 0.02, best.z]
    }
}
