import Foundation
import RealityKit
import simd

/// 部屋に住む猫。言われた居場所へ歩いていき、しばらくすると眠る。
/// どこにいて何を追うかは部屋の側（`RoomStage+Cat`）が決めて渡す。部屋のことは知らず、記録も持たない
final class Cat {
    typealias Posture = CatMoves.Posture

    /// 部屋の中では、本物より少し大きく見せる
    static let size: Float = 1.4

    /// 座ったときの、足元から頭までの高さ
    static let headHeight: Float = 0.3 * size

    /// 追いかける相手
    struct Prey {
        var at: SIMD3<Float>
        /// 獲物の下にある、床や家具の面の高さ
        var floor: Float
        /// 捕まえてよい。掃除の道具なら、近くでじゃれるだけ
        var isToy: Bool
        /// 頭の上に浮かぶ、埃の玉の下の端
        var ball: SIMD3<Float>?
        let ground: CatRoute
    }

    /// 獲物に触れたときの出来事
    enum Touch {
        case caught
        /// はたいた向きと強さ
        case batted(SIMD3<Float>)
        /// 埃の玉を下から押した
        case bumped
    }

    let entity = Entity()
    private(set) var habit: CatHabit
    var onTouch: (Touch) -> Void = { _ in }
    /// 落ち着く先
    var home: SIMD3<Float> { spot ?? .zero }
    /// 前足でつかんでいる所。つかんでいなければ nil
    var grip: SIMD3<Float>? { isGripping ? motion.place + ahead * Self.pawsAhead + [0, 0.05, 0] : nil }
    /// 急に走り出したくなった
    var isRestless: Bool {
        guard let after = habit.dashAfter, posture == .sit, acts.isEmpty, !motion.isBusy, prey == nil else { return false }
        return idle > Float(after) * (1 + 2 * Float(dashes))
    }
    /// 体の形ができて、姿を出せるようになった
    var isReady: Bool { figure != nil }

    private var figure: CatFigure?
    private var kind: CatKind

    /// これからすること。前から順に片付ける
    private enum Act {
        case settle(Posture)
        case walk([SIMD2<Float>])
        case turn(Float)
        case leap(SIMD3<Float>, CatMoves.Leap)
        /// 獲物へ前足を出す
        case swipe
        /// 決まったしぐさ。`from` の姿勢で始まり、同じ姿勢で終わる
        case play([PetClip.Key], from: Posture)

        /// 始める前の姿勢
        var base: Posture? {
            switch self {
            case .settle: nil
            case .play(_, let from): from
            case .walk, .turn, .leap, .swipe: .stand
            }
        }
    }
    private var acts: [Act] = []
    private var motion = PetMotion(.cat, stand: .stand, pose: .sit, size: Cat.size, place: .zero, yaw: 0)
    private(set) var posture = Posture.sit
    private var spot: SIMD3<Float>?

    private var presence: Float = 0
    private var time: Float = 0
    /// 何もしていない秒数
    private var idle: Float = 0
    private var joy: Float = 0
    /// 顔を向ける先への、体からの角度（左右・上下）
    private var gaze = SIMD2<Float>.zero
    private var blink: Float = 0, nextBlink: Float = 2
    private var twitch: Float = 0, nextTwitch: Float = 4
    private var nextHabit: Float = 7
    /// 部屋を見回す向き
    private var wander: Float = 0, nextWander: Float = 3
    private var isMeeting = false

    // 獲物を追っている間
    private var hunt = CatHunt(), prey: Prey?
    /// 次の一手を考えるまで待つ時刻と、追う道を引き直す時刻
    private var waitUntil: Float = 0, nextAim: Float = 0
    /// 道を引いたときに獲物がいた所と、道の行き先
    private var aimedAt = SIMD2<Float>.zero, bound = SIMD2<Float>.zero
    /// 届かない獲物へ、次に跳び上がる時刻
    private var nextJump: Float = 0
    /// 前足が当たる時刻
    private var strikeAt: Float?
    private var isGripping = false, hasTouched = false
    /// 居場所を離れて遊んでいる
    private(set) var isAway = false
    private var isHurrying = false
    private var dashes = 0, hasStretched = false
    /// 前足をそろえて出す所までの、体からの距離
    private static let pawsAhead: Float = 0.165 * size
    private var ahead: SIMD3<Float> { [sin(motion.yaw), 0, cos(motion.yaw)] }

    /// なでられて、うれしくなった度合い。おなかを見せるまでの秒数と比べる
    private var affection: Float = 0
    private var strokedUntil: Float = 0, bellyUntil: Float = 0

    init(kind: CatKind) {
        self.kind = kind
        habit = CatHabit(kind, hour: 12)
        entity.scale = SIMD3(repeating: Self.size)
        entity.isEnabled = false
        Task { [weak self] in
            // 部屋を閉じたあとまで、猫を残さない
            guard let mold = await CatFigure.mold.value else { return }
            self?.dress(mold)
        }
    }

    /// 姿を出せるまで待つ。写真を撮る前に使う
    func prepare() async {
        if let mold = await CatFigure.mold.value { dress(mold) }
    }

    private func dress(_ mold: PetBody.Mold) {
        guard figure == nil, let figure = CatFigure(mold) else { return }
        self.figure = figure
        entity.addChild(figure.entity)
        wear(kind)
    }

    /// 過ごし方を、いまの時刻に合わせる
    func live(at hour: Double) {
        let next = CatHabit(kind, hour: hour)
        guard next != habit else { return }
        if next.period != habit.period, next.period != .midnight, isReady {
            // 動いている途中なら、終わるのを待つ
            guard !motion.isBusy, acts.isEmpty else { return }
            // 時間帯が変わったら、眠っていても起きて、過ごし方を切り替える
            (idle, dashes, hasStretched) = (0, 0, false)
            if posture == .loaf || posture == .curl { acts = [.settle(.sit)] }
        }
        habit = next
    }

    /// 柄を着替える
    func wear(_ kind: CatKind) {
        self.kind = kind
        figure?.wear(kind)
        draw(isCalm: true)
    }

    // MARK: - 呼びかけ

    /// 次の居場所へ向かう。姿を見せる前なら、もうそこにいたことにする
    func go(to next: SIMD3<Float>, over ground: @autoclosure () -> CatRoute) {
        let isFirst = spot == nil || presence < 0.1
        if let spot, simd_distance(spot, next) < 0.05, !isAway, !isFirst { return }
        spot = next
        idle = 0
        guard !isFirst else {
            arrive()
            // 夜ふけに開いたときは、もう眠っている
            if habit.period == .midnight {
                posture = .curl
                motion.put(.curl, at: next, yaw: 0.6)
            }
            return
        }
        stopHunting()
        follow(ground().legs(from: motion.destination, to: next))
        isArriving = true
    }

    private func stopHunting() {
        (isAway, isHurrying, isGripping, strikeAt) = (false, false, false, nil)
        hunt = CatHunt()
    }

    /// 遊び終えたり、走り回るのをやめたりして、居場所へ帰る
    func comeHome(over ground: @autoclosure () -> CatRoute) {
        guard let spot, isAway || isDashing else { return }
        stopHunting()
        idle = 0
        follow(ground().legs(from: motion.destination, to: spot))
        isArriving = true
    }

    /// ひとりで走り回っている
    var isDashing: Bool { isHurrying && !isAway }

    /// 夜の運動会。部屋をひと回り走って、居場所へ帰る
    func dash(over ground: CatRoute) {
        guard let spot else { return }
        dashes += 1
        idle = 0
        isHurrying = true
        var here = motion.place, legs: [CatRoute.Leg] = []
        for next in ground.rounds(from: [here.x, here.z], 3) + [spot] {
            legs += ground.legs(from: here, to: next)
            here = next
        }
        follow(legs)
        isArriving = true
    }

    /// 道のとおりに進む
    private func follow(_ legs: [CatRoute.Leg]) {
        acts = legs.map { leg in
            switch leg {
            case .walk(let path): .walk(path)
            case .leap(let to): .leap(to, .travel)
            }
        }
        // 歩いている途中なら、止まらずに向きを変える
        if motion.isWalking, case .walk(let path)? = acts.first {
            acts.removeFirst()
            motion.walk(along: path, facing: nil, speed: pace(path))
        }
    }

    /// 着いたらこちらを向いて座る
    private var isArriving = false

    /// 途中の動きを見せずに、居場所で座っていることにする
    func arrive() {
        guard let spot else { return }
        (acts, isArriving, posture, idle) = ([], false, .sit, 0)
        stopHunting()
        motion.put(.sit, at: spot, yaw: 0.6)
    }

    func wake() {
        idle = 0
        guard posture == .curl || posture == .loaf, acts.isEmpty else { return }
        acts = posture == .curl ? [.settle(.stand), .play(CatMoves.stretch, from: .stand), .settle(.sit)] : [.settle(.sit)]
    }

    /// なでられた
    func pet() {
        joy = 1
        affection += 0.9
        idle = min(idle, Float(habit.loafAfter))
    }

    var isStroked: Bool { time < strokedUntil }

    /// なで続けている間、呼ばれ続ける
    func stroke() {
        strokedUntil = time + 0.35
        idle = min(idle, Float(habit.loafAfter))
    }

    /// 音に驚いて、その場で跳ねる
    func startle() {
        guard !motion.isFlying, isAway else { return }
        let (keys, flight) = CatMoves.leap(from: motion.place, to: motion.place, .jump(0.16))
        (acts, posture, isJumping, isPouncing) = ([], .stand, false, false)
        motion.play(keys, flight: flight)
    }

    // MARK: - 毎フレーム

    /// `prey` は追いかける相手。`watching` は、追わずに目だけで見るもの
    func tick(_ dt: Float, isPresent: Bool, camera: SIMD3<Float>, prey: Prey?, watching: SIMD3<Float>?, isCalm: Bool) {
        presence += ((isPresent && spot != nil && isReady ? 1 : 0) - presence) * (1 - exp(-dt * 7))
        entity.isEnabled = presence > 0.03
        guard entity.isEnabled else {
            // ここで時刻が止まるので、なでられたままにしない
            strokedUntil = 0
            return
        }
        time += dt
        joy = max(0, joy - dt / 2.4)
        self.prey = prey
        let watching = prey?.at ?? watching
        if watching != nil { wake() }

        let front = atan2(camera.x - motion.place.x, camera.z - motion.place.z)
        if let prey {
            chase(prey)
        } else {
            enjoy(dt, front: front)
        }
        if !motion.isBusy { next(facing: front) }
        motion.tick(dt)
        if let prey { touch(prey) }
        if !motion.isBusy, acts.isEmpty, prey == nil { rest(dt) }

        // 遠くて毛先が見えないときは、毛の層を描かない。部屋の全景では描かず、寄ったときとウィジェットの写真では描く
        figure?.isFluffy = Self.size / simd_distance(camera, motion.place) > 0.055
        let height = atan2(camera.y - motion.place.y - Self.headHeight, hypot(camera.x - motion.place.x, camera.z - motion.place.z))
        look(dt, at: watching, front: front, height: height)
        feel(dt)
        entity.position = motion.place
        entity.orientation = simd_quatf(angle: motion.yaw, axis: [0, 1, 0])
        entity.scale = SIMD3(repeating: Self.size * presence)
        draw(isCalm: isCalm)
    }

    private func pace(_ path: [SIMD2<Float>]) -> Float {
        if isHurrying { return 1.25 * Self.size }
        let length = zip(path, path.dropFirst()).reduce(Float(0)) { $0 + simd_distance($1.0, $1.1) }
        // 遠いほど小走りになる
        return min(max(0.45 + 0.22 * length, 0.5), 1.15) * Self.size
    }

    // MARK: - 獲物を追う

    /// 手が空いていれば、次の一手を決める。追いかけている途中なら、動いた獲物へ道を引き直す
    private func chase(_ prey: Prey) {
        isAway = true
        isHurrying = true
        isArriving = false
        let here = SIMD2(motion.place.x, motion.place.z), there = SIMD2(prey.at.x, prey.at.z)
        // 掃除の道具は動き続けるので、行き先が近すぎるか遠すぎるようになったときだけ、追い直す
        let left = simd_distance(bound, there), isOff = prey.isToy ? simd_distance(aimedAt, there) > 0.2 : left < CatHunt.clearance || left > CatHunt.leap
        if motion.isWalking, time > nextAim, isOff, let foot = foothold(prey) ?? prey.ground.footing(near: there, within: 1.5) {
            (nextAim, aimedAt, bound) = (time + 0.25, there, [foot.x, foot.z])
            let legs = prey.ground.legs(from: motion.place, to: foot)
            if case .walk? = legs.first { follow(legs) }
        }
        guard !motion.isBusy, acts.isEmpty else { return }
        isGripping = false
        // 道具が寄ってきたら、休んでいてもよける
        let isCrowded = !prey.isToy && simd_distance(here, there) < CatHunt.clearance
        guard time > waitUntil || isCrowded else { return }
        (aimedAt, bound) = (there, here)
        // 掃除中は、浮かんだ埃の玉にもときどき手を伸ばす
        if !prey.isToy, !isCrowded, let ball = prey.ball, simd_distance([ball.x, ball.z], there) > CatHunt.clearance, Bool.random(), let foot = prey.ground.footing(near: [ball.x, ball.z], within: 0.15) {
            follow(prey.ground.legs(from: motion.place, to: foot))
            bound = [foot.x, foot.z]
            acts.append(.leap(foot, .jump(min(max(ball.y - foot.y - 0.48 * Self.size, 0.15), 0.6))))
            return pause(prey)
        }
        guard let stand = foothold(prey) else { return prey.isToy ? lookUp(at: prey, there) : sitAndWatch() }
        // 構える所に着いていれば、わずかなずれで見通せなくても、ねらい始める
        let isThere = simd_distance(stand, motion.place) < 0.12
        // 見通せても、飛びついた先に立てなければ、立てる所へ移る
        let foot = landing(on: prey, from: here) ?? (isThere ? landing(on: prey, from: [stand.x, stand.z]) : nil)
        let isClear = prey.ground.sees(there, from: here, on: prey.floor) && (!prey.isToy || foot != nil)
        let isOpen = abs(motion.place.y - prey.floor) < 0.12 && (isThere || isClear)
        switch hunt.next(from: here, yaw: motion.yaw, prey: there, isOpen: isOpen, isSafe: prey.isToy) {
        case .watch: sitAndWatch()
        case .face(let yaw): acts = [.turn(yaw)]
        case .run:
            guard !isThere else { return sitAndWatch() }
            head(to: stand)
        case .stalk: acts = [.play(CatMoves.stalk(wiggles: habit.wiggles), from: .stand)]
        case .pounce:
            guard let foot else { return sitAndWatch() }
            acts = [.leap([foot.x, motion.place.y, foot.y], .pounce)]
            pause(prey)
        case .swipe:
            acts = [.swipe]
            pause(prey)
        case .dodge: head(to: stand)
        }
        func head(to stand: SIMD3<Float>) {
            bound = [stand.x, stand.z]
            follow(prey.ground.legs(from: motion.place, to: stand))
        }
    }

    /// 掃除の道具が相手のときは、少し休みながらじゃれる
    private func pause(_ prey: Prey) { if !prey.isToy { waitUntil = time + Float.random(in: 1.5...3.5) } }

    private func sitAndWatch() {
        waitUntil = time + 0.5
        if posture == .stand { acts = [.settle(.sit)] }
    }

    /// 獲物をねらって構える所。獲物と同じ高さで、見通せる所のうち、いまの向きにいちばん近いもの。
    /// 掃除の道具が棚の上などにあるときは、間合いだけを取って、下から見る
    private func foothold(_ prey: Prey) -> SIMD3<Float>? {
        let there = SIMD2(prey.at.x, prey.at.z), way = SIMD2(motion.place.x, motion.place.z) - there, from = atan2(way.x, way.y)
        var aside: SIMD3<Float>?
        // 狭い所では、もっと近くで構える
        for distance in [CatHunt.standoff, 0.5] + (prey.isToy ? [0.34] : []) {
            for i in 0..<16 {
                let turn = Float((i + 1) / 2) * (i.isMultiple(of: 2) ? 1 : -1) * .pi / 8
                let p = there + SIMD2(sin(from + turn), cos(from + turn)) * distance
                guard let y = prey.ground.ground(at: p) else { continue }
                if !prey.isToy, aside == nil { aside = [p.x, y, p.y] }
                guard abs(y - prey.floor) < 0.12, prey.ground.sees(there, from: p, on: prey.floor) else { continue }
                if !prey.isToy || landing(on: prey, from: p) != nil { return [p.x, y, p.y] }
            }
        }
        return aside
    }

    /// `p` から飛びついて着く所。前足がちょうど獲物に届く所から順に、立てる所を探す。道具には、ぶつからない所で止まる
    private func landing(on prey: Prey, from p: SIMD2<Float>) -> SIMD2<Float>? {
        let there = SIMD2(prey.at.x, prey.at.z), way = simd_normalize(p - there + [0.0001, 0])
        let distances = prey.isToy ? [Self.pawsAhead, 0.16, 0.32, 0.08] : [CatHunt.clearance]
        return distances.map { there + way * $0 }.first { prey.ground.ground(at: $0).map { abs($0 - prey.floor) < 0.12 } ?? false }
    }

    /// 棚の上や、家具のすき間にいて、飛びつけない獲物。そばまで行って前足を出したり、跳び上がったりする
    private func lookUp(at prey: Prey, _ there: SIMD2<Float>) {
        guard let foot = prey.ground.footing(near: there, within: 1.5) else { return sitAndWatch() }
        if simd_distance(foot, motion.place) > 0.3 { return follow(prey.ground.legs(from: motion.place, to: foot)) }
        let off = PetMotion.wrapped(atan2(there.x - motion.place.x, there.y - motion.place.z) - motion.yaw)
        if abs(off) > 0.45 { return acts = [.turn(motion.yaw + off)] }
        guard time > nextJump else { return sitAndWatch() }
        nextJump = time + Float.random(in: 2...4)
        if abs(motion.place.y - prey.floor) < 0.12 { return acts = [.swipe] }
        acts = [.leap(motion.place, .jump(min(max(prey.at.y - motion.place.y - 0.48 * Self.size, 0.15), 0.5)))]
    }

    /// 飛びついた前足や、振った前足が、獲物に届いたか
    private func touch(_ prey: Prey) {
        if let strikeAt, time >= strikeAt {
            self.strikeAt = nil
            if prey.isToy, simd_distance(motion.place + ahead * 0.28, prey.at) < 0.34 {
                onTouch(.batted(ahead * 1.5 + [ahead.z * Float.random(in: -1.6...1.6), 0.7, -ahead.x * Float.random(in: -1.6...1.6)]))
            }
        }
        guard let flight = motion.flight else {
            hasTouched = false
            return
        }
        if !hasTouched, isJumping, flight >= 0.42 {
            hasTouched = true
            onTouch(prey.isToy ? .batted([0, 1.6, 0] + ahead * 0.6) : .bumped)
        }
        guard !hasTouched, isPouncing, flight >= 1 else { return }
        hasTouched = true
        let paws = motion.place + ahead * Self.pawsAhead
        guard prey.isToy, simd_distance(SIMD2(paws.x, paws.z), SIMD2(prey.at.x, prey.at.z)) < 0.24, abs(paws.y - prey.at.y) < 0.35 else { return }
        isGripping = true
        hunt.catchPrey(at: [paws.x, paws.z])
        acts = [.play(CatMoves.nibble, from: .stand)]
        onTouch(.caught)
    }
    private var isJumping = false, isPouncing = false

    /// 手から抜けた
    func loseGrip() { isGripping = false }

    // MARK: - なでられる

    /// なで続けられると、転がっておなかを見せる
    private func enjoy(_ dt: Float, front: Float) {
        let goal = Float(habit.bellyAfter)
        if isStroked { joy = 1 }
        affection = isStroked ? affection + dt : max(0, affection - dt * 0.35)
        if posture == .belly {
            // 転がり終えてから数える
            if isStroked || joy > 0.6 || motion.isBusy { bellyUntil = time + 4.5 }
            affection = 0
            if time > bellyUntil, acts.isEmpty {
                idle = 0
                acts = [.turn(front + 0.35), .settle(.sit)]
            }
        } else if affection > goal, !motion.isBusy, acts.isEmpty {
            affection = 0
            // 着いたところで転がるなら、座り直さない
            (isArriving, isHurrying) = (false, false)
            // おなかは体の左を向くので、左側をこちらへ向けてから
            acts = [.turn(front - .pi / 2 + 0.25), .settle(.belly)]
        }
    }

    /// 次にすることを始める
    private func next(facing front: Float) {
        guard let act = acts.first else {
            if isArriving {
                (isArriving, isHurrying) = (false, false)
                acts = [.turn(front + 0.35), .settle(.sit)]
            }
            return
        }
        if let base = act.base, base != posture { return settle(base) }
        switch act {
        case .settle(let next):
            acts.removeFirst()
            if next != posture { settle(next) }
        case .walk(let path):
            acts.removeFirst()
            motion.walk(along: path, facing: nil, speed: pace(path))
        case .turn(let yaw):
            acts.removeFirst()
            if abs(PetMotion.wrapped(yaw - motion.yaw)) > 0.2 { motion.walk(along: [[motion.place.x, motion.place.z]], facing: yaw, speed: 0) }
        case .play(let keys, _):
            acts.removeFirst()
            motion.play(keys)
        case .swipe:
            acts.removeFirst()
            guard let prey else { return }
            motion.play(CatMoves.swipe(at: simd_quatf(angle: -motion.yaw, axis: [0, 1, 0]).act(prey.at - motion.place) / Self.size))
            strikeAt = time + CatMoves.strikeAfter
        case .leap(let to, let kind):
            let way = to - motion.place, yaw = atan2(way.x, way.z)
            // 跳ぶ先へ体を向けてから
            if hypot(way.x, way.z) > 0.05, abs(PetMotion.wrapped(yaw - motion.yaw)) > 0.12 {
                motion.walk(along: [[motion.place.x, motion.place.z]], facing: yaw, speed: 0)
                return
            }
            acts.removeFirst()
            (isJumping, isPouncing) = (false, false)
            if case .jump = kind { isJumping = true }
            if case .pounce = kind { isPouncing = true }
            let (keys, flight) = CatMoves.leap(from: motion.place, to: to, kind)
            motion.play(keys, flight: flight)
        }
    }

    private func settle(_ next: Posture) {
        motion.play(CatMoves.keys(from: posture, to: next))
        posture = next
    }

    /// 落ち着いているときの過ごし方。しばらくすると香箱を組み、やがて丸くなって眠る
    private func rest(_ dt: Float) {
        // なでられている間は、次の姿勢へ移らない
        guard !isStroked else { return }
        idle += dt
        let loafAfter = Float(habit.loafAfter)
        if habit.period == .morning, !hasStretched, posture == .sit, idle > 1.5 {
            hasStretched = true
            acts = [.play(CatMoves.stretch, from: .stand), .settle(.sit)]
        } else if posture == .sit, idle > nextHabit, idle < loafAfter - 1 {
            nextHabit = idle + Float.random(in: 9...16)
            acts = [.play(CatMoves.groom, from: .sit)]
        } else if posture == .sit, idle > loafAfter {
            acts = [.settle(.loaf)]
        } else if posture == .loaf, idle > Float(habit.sleepAfter) {
            acts = [.settle(.curl)]
        }
        if idle < 0.1 { nextHabit = Float.random(in: 3...6) }
    }

    /// 見るものへ顔を向ける。急に向くときほど、少しだけ遅れて追いつく
    private func look(_ dt: Float, at target: SIMD3<Float>?, front: Float, height: Float) {
        var aim = SIMD2<Float>.zero
        if let target {
            let way = target - motion.place - [0, Self.headHeight, 0]
            aim = [PetMotion.wrapped(atan2(way.x, way.z) - motion.yaw), atan2(way.y, hypot(way.x, way.z))]
        } else if posture == .sit || posture == .loaf, !motion.isBusy {
            if time > nextWander {
                nextWander = time + Float.random(in: 1.6...5)
                // ときどきこちらを見上げる
                isMeeting = Double.random(in: 0...1) < habit.glances
                wander = Float.random(in: -0.8...0.8)
            }
            let isMeeting = isMeeting || joy > 0
            aim = [isMeeting ? PetMotion.wrapped(front - motion.yaw) : wander, isMeeting ? height * 0.75 : 0]
        }
        aim = simd_clamp(aim, [-1.05, -0.5], [1.05, 0.5]) * (posture == .curl ? 0 : 1)
        gaze += (aim - gaze) * (1 - exp(-dt * (target == nil ? 4.5 : 9)))
    }

    /// まばたきと、耳の動き
    private func feel(_ dt: Float) {
        if time > nextBlink { (blink, nextBlink) = (1, time + Float.random(in: 2...6.5)) }
        if time > nextTwitch { (twitch, nextTwitch) = (1, time + Float.random(in: 2.5...8)) }
        blink = max(0, blink - dt / 0.17)
        twitch = max(0, twitch - dt / 0.22)
    }

    /// 決まった姿勢に、呼吸や顔の動きを重ねて描く
    private func draw(isCalm: Bool) {
        guard let figure else { return }
        var pose = motion.pose
        let calm: Float = isCalm ? 0 : 1, sleep: Float = posture == .curl ? 1 : 0, glad = Ease.smooth(0, 0.25, joy)
        pose.neck.y += gaze.x * 0.35
        pose.head.y += gaze.x
        pose.head.x += gaze.y
        pose.lid = max(pose.lid, sin(blink * .pi))
        pose.ears.x += twitch * 0.5 * sin(twitch * .pi)
        // うれしいと、目を細めて頭を手へ押しつける
        pose.lid = max(pose.lid, glad * 0.92)
        pose.head.x += 0.24 * glad * (1 - sleep)
        pose.head.z += 0.16 * sin(time * 5) * glad * calm * (1 - 0.6 * sleep)
        // 尻尾の先は、いつもゆっくり動く
        let sway = sin(time * (1.3 + 3 * glad)) * calm * (motion.isWalking || motion.isFlying ? 0 : 1)
        pose.tailTip.y += sway * (sleep > 0 ? 0.08 : 0.28)
        pose.tailRoot.y += sway * 0.05
        // あおむけでなでられると、前足で宙をもみ、後ろ足をぱたぱたさせる
        if posture == .belly, !motion.isBusy {
            for i in 0..<4 {
                let beat = i < 2 ? sin(time * 4 + Float(i) * .pi) : sin(time * 9 + Float(i) * .pi)
                pose.feet[i].at += SIMD3(0.8, 0.6, 0) * beat * glad * calm * (i < 2 ? 0.012 : 0.007)
            }
        }
        let breath = sin(time * (sleep > 0 ? 1.5 : 2.4)) * calm
        figure.take(pose, smile: glad, pupil: motion.isFlying || prey != nil ? 0.92 : 0.68, swell: breath * (sleep > 0 ? 0.030 : 0.014))
    }
}
