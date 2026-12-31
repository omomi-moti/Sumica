import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 掃除。拭く、時間で進める、「終わった」で仕上げる
extension RoomStage {
    /// 粒が落ち着く場所。家具があればその上に乗る
    func restingPosition(of grain: DustGrain, in zone: ZoneModel) -> SIMD3<Float> {
        var p = zone.rect.point(grain.position.x, grain.position.y)
        p.y = (model.surfaceHeight(p.x, p.z) ?? RoomModel.dustHeight) + 0.006
        return p
    }

    /// 粒を定位置に戻す
    func rest(_ grain: Grain, in zone: ZoneModel?) {
        guard let zone else { return }
        grains[grain.index] = DustGrains.Pose(
            position: restingPosition(of: grain.grain, in: zone), turn: simd_quatf(angle: grain.grain.turn, axis: [0, 1, 0]), scale: grain.isReleased ? 0 : grain.visibleScale
        )
    }

    var isBusy: Bool {
        if garage.isCollecting { return true }
        if case .route = stroke, sessionKind == nil { return true }
        return states.values.contains { $0.finish != nil }
    }

    /// 指が区画の上にあれば拭き始める
    func beginWipe(_ kind: AreaKind, at point: CGPoint) -> Bool {
        guard mode == .live, !isBusy, let area = model.zones[kind], let start = hit(point, in: area) else { return false }
        stroke = .finger(kind, last: nil)
        prepare(for: kind)
        toolBody.position = start
        toolTarget = start
        toolOffset = .zero
        idleTime = 0
        onEvent(.begin)
        continueWipe(at: point)
        return true
    }

    func continueWipe(at point: CGPoint) {
        guard case .finger(let kind, let last) = stroke, let area = model.zones[kind], let p = hit(point, in: area) else { return }
        let from = last ?? p
        let steps = max(1, Int(simd_distance(from, p) / 0.06))
        for i in 1...steps { wipe(kind, at: simd_mix(from, p, SIMD3(repeating: Float(i) / Float(steps)))) }
        toolTarget = [p.x, model.clearance(p.x, p.z), p.z]
        if simd_distance(from, p) > 0.01 { onEvent(.wipe) }
        stroke = .finger(kind, last: p)
        guard let state = states[kind] else { return }
        let progress = min(1, (state.layer?.coverage ?? 1) / 0.72)
        hud.wipeProgress = progress
        if progress >= 1 { finish(kind, gather: Float(Self.gatherSeconds)) }
    }

    func endWipe() {
        if case .finger = stroke { stroke = nil }
    }

    /// 経路に沿って自動で拭く
    func sweep(_ kind: AreaKind, duration: Float) {
        guard mode == .live, !isBusy, let area = model.zones[kind] else { return }
        prepare(for: kind)
        startRoute(kind, route(in: area), duration, finishes: true, in: area)
        onEvent(.begin)
    }

    func route(in area: ZoneModel) -> [MopStep] { MopPath.steps(in: area, of: model, brushRadius: brushRadius) }

    private func startRoute(_ kind: AreaKind, _ points: [MopStep], _ duration: Float, finishes: Bool, in area: ZoneModel) {
        guard let first = points.first else { return }
        stroke = .route(kind, points: points, elapsed: 0, duration: duration, index: 0, finishes: finishes)
        if toolScale < 0.1 {
            toolBody.position = first.position
            toolHeading = first.heading
        }
        toolOffset = toolBody.position - first.position
        toolTarget = first.position
    }

    /// 場所に合う道具に持ち替える。埃の玉は、家具に隠れないよう区画の真上に浮かべる
    private func prepare(for kind: AreaKind) {
        hold(kind.tool)
        guard let area = model.zones[kind] else { return }
        popCount = 0
        ball.center = area.rect.center + [0, max(area.kind.height, 0.5) + 0.75, 0]
    }

    func beginSession(_ kind: AreaKind) {
        sessionKind = kind
        sessionPath = model.zones[kind].map(route) ?? []
        sessionClean = nil
        isLastStroke = false
        grooveTarget = 0.3
        prepare(for: kind)
    }

    /// 時間が進んだ分だけ、道具がひとりでに一筆ぶん動く。`total` 回ですっかり綺麗になり、そのあとは磨き続ける
    func advanceSession(stroke step: Int, of total: Int) {
        guard let kind = sessionKind, let area = model.zones[kind], states[kind]?.finish == nil, !sessionPath.isEmpty else { return }
        completeRoute(kind, in: area)
        isLastStroke = step == total
        guard step <= total else {
            clearLeftovers(kind, in: area)
            return shine(step - total - 1, of: total, kind, in: area)
        }
        startRoute(kind, part(step - 1, of: total, in: sessionPath), Self.strokeSeconds, finishes: false, in: area)
        // 散らかった物も順に片付く
        for clutter in area.clutter.prefix(area.clutter.count * step / total) where !clutter.isTidied {
            clutter.isTidied = true
            if clutter.isShown { sparkle(at: clutter.home + [0, 0.15, 0], count: 5, spread: 0.22) }
        }
        grooveTarget = 0.3 + 0.7 * Float(step) / Float(total)
    }

    private func part(_ index: Int, of count: Int, in path: [MopStep]) -> [MopStep] {
        let from = path.count * index / count
        return Array(path[from..<max(from + 1, path.count * (index + 1) / count)])
    }

    /// 道具の届かない隅まで取りきる。埃の膜は `tickArea` で中央から晴れていく
    private func clearLeftovers(_ kind: AreaKind, in area: ZoneModel) {
        guard sessionClean == nil, let state = states[kind] else { return }
        sessionClean = 0
        release(kind, in: state, near: area.rect.center, radius: 100, spread: 0.4)
        // 玉へ飛ばすには小さすぎる粒も残さない
        for i in state.grains.indices where !state.grains[i].isReleased {
            state.grains[i].isReleased = true
            grains[state.grains[i].index].scale = 0
        }
        sparkle(at: area.rect.center + [0, 0.5, 0], count: 8, spread: min(area.rect.width, area.rect.depth) * 0.4)
    }

    /// 綺麗になったあとの一筆。来た道を行き来して、次の一筆まで休まず磨く。家具も1つずつ光って跳ねる
    private func shine(_ step: Int, of total: Int, _ kind: AreaKind, in area: ZoneModel) {
        let parts = max(1, total * 2 / 5)
        let path = (step / parts).isMultiple(of: 2) ? sessionPath.reversed() : sessionPath
        startRoute(kind, part(step % parts, of: parts, in: path), Self.shineSeconds, finishes: false, in: area)
        let pieces = model.furniture.filter { $0.zone == kind && !$0.kind.isFlat }
        guard !pieces.isEmpty else { return }
        let piece = pieces[step % pieces.count]
        popCount = step % 4
        pop(piece)
        sparkle(at: piece.home + [0, 0.45, 0], count: 5, spread: 0.28)
    }

    /// 前の一筆がまだ途中なら、残りを先に済ませる
    private func completeRoute(_ kind: AreaKind, in area: ZoneModel) {
        guard case .route(kind, let points, _, _, let index, _) = stroke else { return }
        for point in points[min(index, points.count)...] { stamp(kind, point) }
        stroke = nil
    }

    /// 「終わった」。残りの埃をすべて集めて、弾けさせる
    func finishSession() {
        guard let kind = sessionKind, let area = model.zones[kind] else { return }
        completeRoute(kind, in: area)
        sessionClean = nil
        finish(kind, gather: reduceMotion ? 0.15 : Float(Self.gatherSeconds))
    }

    func endSession() {
        // 綺麗なまま終えたら、膜を戻す間に汚れがちらつかないよう、見た目をいまの記録に合わせる
        if let sessionKind, sessionClean != nil { states[sessionKind]?.shown = Float(dirtiness(sessionKind)) }
        sessionClean = nil
        sessionKind = nil
        stroke = nil
        grooveTarget = 0
        ball.amount = 0
        for area in model.zones.values { for clutter in area.clutter { clutter.isTidied = false } }
    }

    private func stamp(_ kind: AreaKind, _ step: MopStep) {
        for p in step.wipes { wipe(kind, at: [p.x, step.position.y, p.y]) }
    }

    private func wipe(_ kind: AreaKind, at p: SIMD3<Float>) {
        guard let area = model.zones[kind], let state = states[kind] else { return }
        // 掃除中は、道具の通った脇に筋が残らないよう広めに取る
        let radius = sessionKind == nil ? brushRadius : brushRadius * 1.25
        state.layer?.wipe(at: area.rect.uv(of: p), radius: radius)
        if release(kind, in: state, near: p, radius: radius) { onEvent(.tick) }
    }

    /// 範囲の粒を舞い上がらせ、埃の玉へ送る
    @discardableResult
    private func release(_ kind: AreaKind, in state: AreaState, near p: SIMD3<Float>, radius: Float, spread: Float = 0) -> Bool {
        var released = false
        let share = 1 / Float(max(1, state.grains.count { $0.scale > 0.05 }))
        for i in state.grains.indices where !state.grains[i].isReleased && state.grains[i].scale > 0.05 {
            let from = grains[state.grains[i].index].position, offset = SIMD2(from.x - p.x, from.z - p.z)
            guard simd_length(offset) < radius else { continue }
            state.grains[i].isReleased = true
            let outward = simd_length(offset) > 0.01 ? simd_normalize(offset) : [0, 1]
            let turn = state.grains[i].grain.turn
            flakes.append(Flake(
                index: state.grains[i].index, kind: kind, from: from,
                swing: SIMD3(outward.x * 0.55, 0.35 + 0.35 * abs(sin(turn)), outward.y * 0.55) + toolVelocity * 0.10,
                duration: spread > 0 ? 0.42 + 0.14 * abs(cos(turn)) : 0.75 + 0.4 * abs(cos(turn)),
                size: state.grains[i].scale, share: share, delay: spread * abs(sin(turn * 3))
            ))
            released = true
        }
        return released
    }

    func finish(_ kind: AreaKind, gather: Float) {
        guard let state = states[kind], let area = model.zones[kind], state.finish == nil else { return }
        stroke = nil
        state.finish = Finish(origin: area.rect.uv(of: area.rect.center), gather: gather)
        hud.wipeProgress = 1
        // 残りの粒を一斉に吸い上げる。弾けるまでに全部が届くよう、出だしだけばらす
        release(kind, in: state, near: area.rect.center, radius: 100, spread: gather * 0.38)
        for clutter in area.clutter { clutter.isTidied = true }
        if gather > 0.6 { onEvent(.gather) }
    }

    private func completeFinish(_ kind: AreaKind) {
        guard let state = states[kind], let area = model.zones[kind] else { return }
        state.finish = nil
        for clutter in area.clutter { clutter.isTidied = false }
        onCleaned(kind)
        // ここで汚れ度が 0 になるので、マスクを戻しても埃は見えない
        state.shown = 0
        state.layer?.reset()
        for i in state.grains.indices {
            state.grains[i].isReleased = false
            state.grains[i].scale = 0
            rest(state.grains[i], in: area)
        }
        hud.wipeProgress = 0
        // 掃除中の拍は、ここで静かに止める
        grooveTarget = 0
    }

    func tickRoute(_ dt: Float) {
        guard case .route(let kind, let points, var elapsed, let duration, var index, let finishes) = stroke else { return }
        elapsed += dt
        let progress = Ease.inOut(Ease.clamp(elapsed / duration))
        let along = progress * Float(points.count - 1), end = min(points.count - 1, Int(along))
        while index <= end {
            stamp(kind, points[index])
            index += 1
        }
        let next = points[min(end + 1, points.count - 1)]
        toolTarget = simd_mix(points[end].position, next.position, SIMD3(repeating: along - Float(end)))
        turnTool(toward: points[end].heading, 1)
        hud.wipeProgress = progress
        // 綺麗になったあとは、道具の通った所がきらきら光る
        if sessionClean != nil, Int(elapsed / 0.5) != Int((elapsed - dt) / 0.5) { sparkle(at: toolTarget + [0, 0.12, 0], count: 3, spread: 0.2) }
        stroke = .route(kind, points: points, elapsed: elapsed, duration: duration, index: index, finishes: finishes)
        guard elapsed >= duration else { return }
        if finishes { return finish(kind, gather: 0.5) }
        stroke = nil
        if isLastStroke, let area = model.zones[kind] { clearLeftovers(kind, in: area) }
    }

    func capped(_ raw: Float) -> Float { min(raw, Float(Tuning.dirtinessDisplayCap)) }

    func tickArea(_ kind: AreaKind, _ dt: Float) {
        guard let area = model.zones[kind], let state = states[kind] else { return }
        let isTracked = tracked.contains(kind)

        // 仕上げの間は、いまの汚れを保ったままマスクだけを広げる
        if var finish = state.finish {
            finish.elapsed += dt
            ball.tension = finish.hasBurst ? 0 : Ease.smooth(finish.gather * 0.25, finish.gather, finish.elapsed)
            if finish.elapsed >= finish.gather, !finish.hasBurst {
                finish.hasBurst = true
                burst(kind, in: area)
            }
            let wave = (finish.elapsed - finish.gather) / 0.85
            if wave > 0 {
                let reach = simd_length(SIMD2(area.rect.width, area.rect.depth)) / 2 + 0.5
                let radius = reach * (1 - (1 - Ease.clamp(wave)) * (1 - Ease.clamp(wave)))
                state.layer?.clear(from: finish.origin, radius: radius)
                // 波が届いた家具から順に跳ねる
                let center = area.rect.point(finish.origin.x, finish.origin.y)
                for piece in model.furniture where piece.zone == kind && !finish.hopped.contains(piece.id) {
                    guard simd_distance(SIMD2(piece.home.x, piece.home.z), SIMD2(center.x, center.z)) < radius else { continue }
                    finish.hopped.insert(piece.id)
                    piece.isClean = true
                    pop(piece)
                }
            }
            state.finish = finish
            if wave >= 0.8, catZone != kind { sendCat(to: kind) }
            if wave >= 1.7 { completeFinish(kind) }
        } else {
            var target = mode == .live && isTracked && !isRemodeling ? Float(dirtiness(kind)) : 0
            var pace: Float = 3
            if let peek, peek.kind == kind {
                target = peek.level
                pace = 12
            } else if sessionKind == kind { pace = 9 }
            // 起動画面に隠れている間に、いまの汚れに合わせておく
            if sessionKind == kind, let elapsed = sessionClean, elapsed < 1 {
                let reach = simd_length(SIMD2(area.rect.width, area.rect.depth)) / 2 + 0.4
                sessionClean = elapsed + dt
                state.layer?.clear(from: [0.5, 0.5], radius: reach * min(1, elapsed + dt))
            }
            state.shown += (target - state.shown) * (isReady ? 1 - exp(-dt * pace) : 1)
            if case .finger(kind, _) = stroke {} else if case .route(kind, _, _, _, _, _) = stroke {} else if sessionKind != kind {
                // 途中で手を離したら、埃は静かに戻る
                if state.layer?.settle(dt) == true {
                    hud.wipeProgress = max(0, hud.wipeProgress - dt * 1.4)
                    ball.amount = max(0, ball.amount - dt * 1.4)
                }
                for i in state.grains.indices where state.grains[i].isReleased && !flakes.contains(where: { $0.index == state.grains[i].index }) {
                    state.grains[i].isReleased = false
                    state.grains[i].scale = 0
                    rest(state.grains[i], in: area)
                }
            }
        }

        let level = capped(state.shown)
        state.layer?.update(level: level, dt: dt)

        let clay: Float = isTracked || isRemodeling || mode == .blueprint ? 0 : 1
        for (index, piece) in model.furniture.enumerated() where piece.zone == kind {
            var remaining: Float = 0
            // 色の書き換えは重い。汚れが動いている間は、3フレームで一巡させる
            let isTurn = (index + frame).isMultiple(of: 3) || piece.flash > 0
            for part in piece.parts {
                let mask = state.layer.map { layer in part.samples.reduce(0) { $0 + layer.maskValue(at: $1) } / Float(part.samples.count) } ?? 1
                if isTurn { part.apply(level: level * mask, clay: clay, flash: piece.flash) }
                remaining += mask
            }
            remaining /= Float(max(1, piece.parts.count))
            if remaining > 0.6 { piece.isClean = false }
            // 拭き終わった家具は、その場で1つずつ返事をする
            if remaining < 0.22, !piece.isClean, level > 0.05, state.finish == nil {
                piece.isClean = true
                pop(piece)
                sparkle(at: piece.home + [0, 0.45, 0], count: 4, spread: 0.24)
            }
        }

        for i in state.grains.indices where !state.grains[i].isReleased {
            let grain = state.grains[i].grain
            let scale = grain.size * Ease.smooth(grain.threshold, grain.threshold + 0.08, state.shown)
            guard abs(scale - state.grains[i].scale) > 0.002 else { continue }
            state.grains[i].scale = scale
            grains[state.grains[i].index].scale = state.grains[i].visibleScale
        }

        let isFinishing = state.finish != nil
        for clutter in area.clutter {
            let wanted = mode == .live && isTracked && !isRemodeling && !clutter.isTidied && !isFinishing && state.shown > clutter.threshold
            // 境目でちらつかないよう、消える側には余裕を持たせる
            if wanted { clutter.isShown = true } else if isFinishing || isRemodeling || clutter.isTidied || state.shown < clutter.threshold - 0.04 { clutter.isShown = false }
            animate(clutter, dt)
        }
    }

    private func animate(_ clutter: Clutter, _ dt: Float) {
        let target: Float = clutter.isShown ? 1 : 0
        guard clutter.presence != target else { return }
        let speed: Float = clutter.isShown ? 1.8 : 2.6
        clutter.presence = clutter.isShown ? min(1, clutter.presence + dt * speed) : max(0, clutter.presence - dt * speed)
        let t = clutter.presence
        clutter.entity.isEnabled = t > 0
        if clutter.isShown {
            clutter.entity.position = clutter.home + [0, (1 - Ease.outBounce(t)) * 0.7, 0]
            clutter.entity.scale = SIMD3(repeating: max(0.01, Ease.outBack(min(1, t * 1.8))))
        } else {
            // ぴょんと跳ねて消える
            clutter.entity.position = clutter.home + [0, sin((1 - t) * .pi * 0.75) * 0.5, 0]
            clutter.entity.scale = SIMD3(repeating: max(0.01, Ease.smooth(0, 0.6, t)))
        }
    }

    func hide(_ clutter: Clutter) {
        clutter.presence = 0
        clutter.isShown = false
        clutter.isTidied = false
        clutter.entity.isEnabled = false
    }

    func tickTool(_ dt: Float) {
        // 掃除中は一筆ごとに引っ込めず、その場で拍に乗って待つ
        let isWaiting = stroke == nil && sessionKind.map { states[$0]?.finish == nil && grooveTarget > 0 } == true && toolScale > 0.3
        let isActive = stroke != nil || isWaiting
        toolScale += ((isActive ? 1 : 0) - toolScale) * (1 - exp(-dt * (isActive ? 16 : 9)))
        toolBody.isEnabled = toolScale > 0.02
        guard toolBody.isEnabled else { return }
        let previous = toolBody.position
        var goal = toolTarget
        if isWaiting, !reduceMotion, let beat = beat() { goal.y += 0.07 * abs(sin(.pi * beat)) }
        if case .route = stroke {
            // 経路は家具をよけてあるので、遅れて角を切らないよう、ぴったりなぞる
            toolOffset *= exp(-dt * 12)
            toolBody.position = goal + toolOffset
        } else {
            toolBody.position = simd_mix(previous, goal, SIMD3(repeating: 1 - exp(-dt * 26)))
        }
        let velocity = (toolBody.position - previous) / max(dt, 0.001)
        toolVelocity = simd_mix(toolVelocity, velocity, SIMD3(repeating: 0.25))
        toolBody.scale = SIMD3(repeating: max(toolScale, 0.01))
        // 柄は手前へ倒し、動く向きへ少し傾ける
        let right = rig.pose.orientation.act([1, 0, 0])
        let lean = max(-0.35, min(0.35, simd_dot(toolVelocity, right) * 0.10))
        toolBody.orientation = simd_quatf(angle: rig.pose.yaw, axis: [0, 1, 0]) * simd_quatf(angle: -lean, axis: [0, 0, 1])
        if case .finger = stroke, simd_length(SIMD2(toolVelocity.x, toolVelocity.z)) > 0.2 {
            turnTool(toward: atan2(toolVelocity.x, toolVelocity.z), 1 - exp(-dt * 14))
        }
        leanVacuum()
        let upright = toolBody.orientation.inverse
        toolHead.orientation = upright * simd_quatf(angle: toolHeading, axis: [0, 1, 0])
        toolHead.position = upright.act(scrub(dt))
    }

    /// スポンジが小さく輪を描く分のずれ。輪が区画からはみ出す所では、縁に沿わせる
    private func scrub(_ dt: Float) -> SIMD3<Float> {
        guard tool == .sponge, !reduceMotion, case .route(let kind, _, _, _, _, _) = stroke, let rect = model.zones[kind]?.rect else { return .zero }
        scrubTurn = (scrubTurn + dt * 15).truncatingRemainder(dividingBy: 2 * .pi)
        let p = toolBody.position, margin: Float = 0.1
        let x = p.x + cos(scrubTurn) * Self.scrubRadius, z = p.z + sin(scrubTurn) * Self.scrubRadius
        return [min(max(x, rect.minX + margin), rect.maxX - margin) - p.x, 0, min(max(z, rect.minZ + margin), rect.maxZ - margin) - p.z]
    }

    /// 頭を進む向きと直角に構える。前後の形が同じなので、近いほうへ回す
    private func turnTool(toward heading: Float, _ amount: Float) {
        toolHeading += (heading - toolHeading).remainder(dividingBy: .pi) * amount
    }
}
