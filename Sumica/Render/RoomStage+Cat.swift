import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 猫と、猫のために部屋が覚えておくこと。`RoomStage` には、これを1つだけ置く
struct CatCorner {
    let cat: Cat
    /// 猫じゃらし。`play` の間だけ出ている
    let wand = CatWand()
    /// なでたときに飛ぶハートの形
    let heart: MeshResource
    /// 猫が落ち着いている区画。区画の外なら nil
    var zone: AreaKind?
    /// 居場所が決まっている
    var hasSpot = false
    /// 歩ける所の地図。作るのに時間がかかるので、間取りが変わるまで使い回す
    var ground: CatRoute?
    /// なで続けている秒数と、掃除を始めてからの秒数
    var strokeTime: Float = 0, sessionTime: Float = 0
    /// いまの仕上げの、弾けた音を聞いた
    var hasHeard = false

    /// 間取りが変わった。居場所と地図を決め直す
    mutating func forget() { (hasSpot, ground) = (false, nil) }
}

/// 家具のうち、猫が乗って遊べる物
private extension Furniture {
    var isSoft: Bool { kind.family.spec.catSits }
}

extension CatRoute {
    /// 部屋の家具と間仕切りから、道のりに要る値だけを写す。敷物は踏んで歩く
    init(_ model: RoomModel) {
        let blocks = model.furniture.filter { !$0.kind.isFlat }.map { piece in
            Block(
                center: [piece.home.x, piece.home.z], size: piece.kind.footprint, facing: piece.facing,
                top: piece.isSoft ? { piece.surfaceHeight($0.x, $0.y) } : nil
            )
        }
        self.init(bounds: model.bounds, blocks: blocks, fences: model.fences, floor: RoomModel.floorHeight)
    }
}

/// 猫と部屋をつなぐ。居場所を決め、なでる・猫じゃらし・掃除中のじゃれを受け持つ。
/// 部屋の側から猫へ指図はせず、`tickCat` が部屋の様子を見て決める
extension RoomStage {
    var cat: Cat { corner.cat }
    var wand: CatWand { corner.wand }

    /// 猫に触れたら、なでたことにする
    func petCat(at point: CGPoint) -> Bool {
        guard isCat(at: point) else { return false }
        petCat()
        return true
    }

    func isCat(at point: CGPoint) -> Bool {
        let feet = cat.entity.position
        guard cat.entity.isEnabled, let p = rig.project(feet + [0, Cat.headHeight / 2, 0]), let low = rig.project(feet), let high = rig.project(feet + [0, Cat.headHeight, 0]) else { return false }
        // 寄ると大きく写るので、触れる広さも合わせて広げる
        return hypot(p.x - point.x, p.y - point.y) < max(34, hypot(high.x - low.x, high.y - low.y) * 0.65)
    }

    /// 猫の居場所の、画面上の位置を伝える。読み上げの要素を重ねるのに使う
    private func tickCatAnchor() {
        let point = cat.entity.isEnabled ? rig.project(cat.home + [0, 0.2, 0]) : nil
        guard let point, let old = hud.catAnchor else {
            if hud.catAnchor != point { hud.catAnchor = point }
            return
        }
        if abs(old.x - point.x) + abs(old.y - point.y) > 0.4 { hud.catAnchor = point }
    }

    func petCat() {
        // 走り回っていても、寄ってもらったら切り上げて帰ってくる
        if cat.isDashing { cat.comeHome(over: ground()) }
        cat.pet()
        for side in [Float(-1), 0, 1] { heart(side, delay: (side + 1) * 0.14) }
        onEvent(.purr)
    }

    /// 指でなでている間、動くたびに呼ぶ
    func strokeCat(at point: CGPoint) {
        guard isCat(at: point) else { return }
        cat.stroke()
        idleTime = 0
    }

    private func heart(_ side: Float, delay: Float = 0) {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color.tint = RGB(0xFF8FA0).uiColor
        add(corner.heart, material, at: cat.entity.position + [side * 0.10, Cat.headHeight, 0], velocity: [side * 0.25, 0.75, 0], gravity: 0, life: 1.1, size: 0.11, delay: delay, spin: 0)
    }

    static func heartMesh(_ kit: Kit) -> MeshResource {
        var heart = Path()
        heart.move(to: CGPoint(x: 0, y: -0.42))
        heart.addCurve(to: CGPoint(x: 0, y: 0.26), control1: CGPoint(x: -0.78, y: 0.10), control2: CGPoint(x: -0.36, y: 0.66))
        heart.addCurve(to: CGPoint(x: 0, y: -0.42), control1: CGPoint(x: 0.36, y: 0.66), control2: CGPoint(x: 0.78, y: 0.10))
        return kit.extrude(heart, depth: 0.06)
    }

    // MARK: - 猫じゃらし

    /// 猫じゃらしを出して、猫のまわりを広く映す
    func takeOutWand() {
        let right = rig.pose.orientation.act([1, 0, 0]), near = simd_normalize(SIMD3(camera.position.x - cat.home.x, 0, camera.position.z - cat.home.z + 0.001))
        // 猫と同じ高さで、猫が立てる所に出す。物の陰には出さない
        let sides: [SIMD2<Float>] = [[0.6, 0.2], [-0.6, 0.2], [0.45, -0.3], [-0.45, -0.3]]
        let spots: [SIMD3<Float>] = sides.map { cat.home + right * $0.x + near * $0.y }
        let ground = ground(), open = spots.first { p in
            guard let y = ground.ground(at: [p.x, p.z]) else { return false }
            return abs(y - cat.home.y) < 0.05
        }
        wand.take(out: reachable(open ?? cat.home + near * 0.4))
        move(to: .play, over: 0.6)
    }

    /// 指の指す所へ動かす。穂が指に隠れないよう、少し上を指していることにする
    func moveWand(to point: CGPoint) {
        guard shot == .play else { return }
        let ray = rig.ray(at: CGPoint(x: point.x, y: point.y - 56))
        guard ray.direction.y < -0.01 else { return }
        // 上から少しずつ下ろし、最初に触れた面に出す。家具や間仕切りの陰には隠れない
        let step: Float = 0.03
        var height: Float = 2.2, p = SIMD3<Float>.zero
        repeat {
            height -= step
            p = ray.origin + ray.direction * ((height - ray.origin.y) / ray.direction.y)
        } while height > RoomModel.floorHeight && height > model.top(p.x, p.z)
        wand.aim = reachable(p)
        wand.isHeld = true
        idleTime = 0
    }

    /// 指を離すと、その場で揺れ続ける
    func releaseWand() { wand.isHeld = false }

    /// 壁の外へ出さず、床や家具の面から少し浮かせる
    private func reachable(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let b = model.bounds, x = min(max(p.x, b.minX + 0.12), b.maxX - 0.12), z = min(max(p.z, b.minZ + 0.12), b.maxZ - 0.12)
        return [x, model.top(x, z) + 0.10, z]
    }

    func handle(_ touch: Cat.Touch) {
        switch touch {
        case .caught:
            sparkle(at: wand.tip, count: 4, spread: 0.14)
            onEvent(.land)
        case .batted(let push):
            wand.bat(push)
            onEvent(.tick)
        case .bumped: ball.bump()
        }
    }

    // MARK: - 毎フレーム

    /// のどを1度鳴らす長さ。触覚もこの長さに合わせる
    nonisolated static let purrSeconds: Float = 0.868

    func tickCat(_ dt: Float) {
        cat.live(at: hour())
        let isFinishing = watchFinish()
        if !isFinishing { placeCat() }
        let before = corner.strokeTime, now = cat.isStroked ? before + dt : 0
        corner.strokeTime = now
        if now > 0 {
            // のどを鳴らす震えを、切れ目なくつなぐ
            if before == 0 || Int(now / Self.purrSeconds) != Int(before / Self.purrSeconds) { onEvent(.purr) }
            if Int(now / 0.6) != Int(before / 0.6) { heart(Float.random(in: -1...1)) }
        }

        corner.sessionTime = sessionKind == nil ? 0 : corner.sessionTime + dt
        let prey = quarry()
        if prey == nil {
            // 仕上げの間は、その場で見届ける
            if cat.isAway, !isFinishing { cat.comeHome(over: ground()) }
            if cat.isRestless, shot == .overview, !isRemodeling, !reduceMotion { cat.dash(over: ground()) }
        }
        cat.tick(
            dt, isPresent: mode == .live && (!isRemodeling || shot == .cat) && shot != .plan && !isInGarage, camera: camera.position,
            prey: prey, watching: shot == .play ? wand.tip : sessionKind != nil && toolBody.isEnabled ? toolBody.position : nil, isCalm: reduceMotion
        )

        // つかまれた穂は、大きく引くと抜ける
        if let grip = cat.grip, wand.isHeld, hypot(grip.x - wand.aim.x, grip.z - wand.aim.z) > 0.45 { cat.loseGrip() }
        wand.pinned = cat.grip
        let hand = camera.position - wand.tip, right = rig.pose.orientation.act([1, 0, 0])
        wand.tick(dt, isOut: shot == .play, toward: simd_normalize(simd_normalize(SIMD3(hand.x, 0, hand.z + 0.001)) * 0.35 + right * 0.6), isCalm: reduceMotion)
        // 歩いている猫に寄ったら、着くまで追いかけて映す
        if shot == .cat { rig.goal.target = catFocus }
        tickCatAnchor()
    }

    /// 仕上げの間は true。弾けた音に跳ね、波が通り過ぎたら、綺麗になった所へ向かう
    private func watchFinish() -> Bool {
        var current: (kind: AreaKind, finish: Finish)?
        for (kind, state) in states { if let finish = state.finish { current = (kind, finish) } }
        let hasBurst = current?.finish.hasBurst == true
        if hasBurst, !corner.hasHeard { cat.startle() }
        corner.hasHeard = hasBurst
        guard let current else { return false }
        if current.finish.wave >= 0.8, corner.zone != current.kind { sendCat(to: current.kind) }
        return true
    }

    private func ground() -> CatRoute {
        let ground = corner.ground ?? CatRoute(model)
        corner.ground = ground
        return ground
    }

    /// 猫が追いかける相手。猫じゃらしか、掃除中の道具
    private func quarry() -> Cat.Prey? {
        // 動きを減らす設定なら、猫じゃらしも掃除の道具も、居場所から目で追うだけ
        guard mode == .live, cat.isReady, !reduceMotion else { return nil }
        // 揺れるたびに高さが変わって見えないよう、指の指す所の下を見る
        if shot == .play { return Cat.Prey(at: wand.tip, floor: model.top(wand.aim.x, wand.aim.z), isToy: true, ground: ground()) }
        // 掃除を始めてすぐは邪魔をせず、少しして見に来る
        guard let sessionKind, states[sessionKind]?.finish == nil, toolBody.isEnabled, corner.sessionTime > 6 else { return nil }
        let tool = toolBody.position
        return Cat.Prey(at: tool, floor: model.top(tool.x, tool.z), isToy: false, ball: ball.bottom, ground: ground())
    }

    // MARK: - 居場所

    /// いちばん綺麗な区画へ行く。どこも綺麗でなければ、区画の外の床で待つ
    func placeCat() {
        // 模様替えの間は家具が動く。終えたら、居場所も地図も決め直す
        if isRemodeling { corner.forget() }
        // 寄っている間に動くと、画面の外へ出ていってしまう。離れてから決め直す
        guard mode == .live, !isRemodeling, shot != .cat, shot != .play, peek == nil, sessionKind == nil else { return }
        // 画面に見えている汚れは遅れて変わるので、記録のほうで決める。模様替えの直後は、どこも綺麗に見えている
        let levels = model.zones.keys.filter(tracked.contains).map { (kind: $0, level: dirtiness($0)) }
        var next: AreaKind?
        if let best = levels.min(by: { ($0.level, $0.kind.rawValue) < ($1.level, $1.kind.rawValue) }), best.level < 0.35 {
            let current = levels.first { $0.kind == corner.zone }?.level ?? 1
            // 差がわずかなら動かない。行ったり来たりさせない
            next = current < 0.35 && current - best.level < 0.12 ? corner.zone : best.kind
        }
        guard next != corner.zone || !corner.hasSpot else { return }
        (corner.zone, corner.hasSpot) = (next, true)
        cat.go(to: catSpot(in: next), over: ground())
    }

    /// 猫を選ぶ間、猫に寄る。家具を動かしたあとなので、居場所を今の間取りで決め直す
    func showCat() {
        cat.go(to: catSpot(in: corner.zone.flatMap { model.zones[$0] == nil ? nil : $0 }), over: ground())
        move(to: .cat, over: 0.5)
    }

    /// 猫に寄ったときに、画面の真ん中に置く所
    private var catFocus: SIMD3<Float> { (cat.entity.isEnabled ? cat.entity.position : cat.home) + [0, 0.22, 0] }

    /// 猫に寄る視点と、猫じゃらしで遊ぶ視点。`turnsAside` なら、猫が家具に隠れない向きへ回り込む
    func catPose(for shot: Shot, turnsAside: Bool) -> CameraPose {
        let fov: Float = 26
        guard shot == .play else {
            let pitch: Float = 0.50, yaw = rig.goal.pitch > 1.4 ? nearest(0.62) : rig.goal.yaw
            return CameraPose(
                yaw: turnsAside ? openYaw(from: yaw, pitch: pitch) : yaw, pitch: pitch,
                distance: rig.distance(toFitWidth: 0.90, height: 0.86, free: 0.5, fov: fov) * currentZoom,
                fov: fov, target: catFocus, lift: 0.13
            )
        }
        // 居場所は壁ぎわのことが多い。部屋の内側へ寄せて、走れる床を映す
        let center = model.bounds.center, middle = SIMD3(center.x, cat.home.y, center.z)
        return CameraPose(
            yaw: rig.goal.yaw, pitch: 0.80, distance: rig.distance(toFitWidth: 2.3, height: 2.3, free: 0.62, fov: fov) * currentZoom,
            fov: fov, target: simd_mix(cat.home, middle, [0.35, 0, 0.35]) + [0, 0.15, 0], lift: 0.10
        )
    }

    /// 猫が家具の陰に入らない、いまの向きからいちばん近い向き。どこからも隠れるなら、いちばんよく見える向き
    func openYaw(from yaw: Float, pitch: Float) -> Float {
        var best = yaw, fewest = Int.max
        for step in 0...12 {
            for turn in step == 0 ? [0] : [Float(step), -Float(step)] {
                // 体が見えることを優先し、転がっておなかを見せるときに頭が来る左側も、できるだけ空ける
                let hidden = hiddenSpots(yaw: yaw + turn * 0.2, pitch: pitch) * 10 + hiddenSpots(yaw: yaw + turn * 0.2, pitch: pitch, across: [-0.36])
                if hidden < fewest { (best, fewest) = (yaw + turn * 0.2, hidden) }
                if hidden == 0 { return best }
            }
        }
        return best
    }

    /// 猫の居場所の左右（`across`）それぞれの低い所と高い所のうち、その向きから見て家具や間仕切りに隠れる数
    func hiddenSpots(yaw: Float, pitch: Float, across: [Float] = [-0.24, 0, 0.24]) -> Int {
        let way = SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)), side = SIMD3(cos(yaw), 0, -sin(yaw))
        var hidden = 0
        for across in across {
            for height in [Float(0.10), 0.34] {
                let spot = cat.home + side * across + [0, height, 0]
                let isBlocked = stride(from: Float(0.15), to: 4, by: 0.1).contains { reach in
                    let p = spot + way * reach
                    return p.y < 2 && model.top(p.x, p.z) > p.y
                }
                if isBlocked { hidden += 1 }
            }
        }
        return hidden
    }

    /// 着替えたところを見せるので、眠っていたら起きる
    func wearCat(_ kind: CatKind) {
        cat.wear(kind)
        cat.wake()
    }

    func sendCat(to kind: AreaKind) {
        (corner.zone, corner.hasSpot) = (kind, true)
        cat.go(to: catSpot(in: kind), over: ground())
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
        return [best.x, RoomModel.floorHeight, best.z]
    }
}
