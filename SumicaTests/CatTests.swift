import CoreGraphics
import Foundation
import RealityKit
import simd
import Testing
@testable import Sumica

/// 猫の体・動き・道のり・選んだ柄の保存
struct CatTests {
    /// 作るのに時間がかかるので、アプリが作る1つを使い回す
    private func mold() async throws -> PetBody.Mold { try #require(await CatFigure.mold.value) }

    // MARK: - 体の面

    /// どの辺も、逆向きにたどる相手と同じ数だけあれば、穴も裏返りもない
    private func isClosed(_ shape: PetShape) -> Bool {
        var edges: [SIMD2<UInt32>: Int] = [:]
        for t in stride(from: 0, to: shape.triangles.count, by: 3) {
            for k in 0..<3 { edges[[shape.triangles[t + k], shape.triangles[t + (k + 1) % 3]], default: 0] += 1 }
        }
        return edges.allSatisfy { edges[[$0.key.y, $0.key.x]] == $0.value }
    }

    /// 閉じた面なら、表が外を向いているときに正になる
    private func volume(_ shape: PetShape) -> Float {
        stride(from: 0, to: shape.triangles.count, by: 3).reduce(Float(0)) { sum, t in
            let corners = (0..<3).map { shape.positions[Int(shape.triangles[t + $0])] }
            return sum + simd_dot(corners[0], simd_cross(corners[1], corners[2])) / 6
        }
    }

    @Test func 体は穴のないひと続きの面でできている() async throws {
        let shape = try await mold().shape
        #expect(isClosed(shape))
        #expect(volume(shape) > 0)
        #expect(shape.positions.allSatisfy { simd_length($0).isFinite } && shape.normals.allSatisfy { abs(simd_length($0) - 1) < 0.001 })
    }

    @Test func どの頂点もいずれかの骨について動く() async throws {
        #expect(try await mold().shape.influences.allSatisfy { abs($0.weights.sum() - 1) < 0.001 && $0.weights.min() >= 0 && $0.bones.max() < PetPlan.Bones.count })
    }

    /// 1つでも欠けたり、絵の外へはみ出したりすると、毛の抜けた所ができる
    @Test func 体の面はどこも絵の上に広げられている() async throws {
        let mold = try await mold(), opened = mold.opened
        #expect(opened.triangles.count == mold.shape.triangles.count)
        #expect(opened.sources.count == opened.coordinates.count && Set(opened.sources).count == mold.shape.positions.count)
        #expect(opened.coordinates.allSatisfy { $0.min() >= 0 && $0.max() <= 1 })
    }

    @Test func 値を変えると別の体型も同じ仕組みで作れる() async throws {
        var plan = PetPlan.cat
        // 目を粗くし、胴を太く、尻尾をなくす
        (plan.cell, plan.fineCell) = (0.011, 0.011)
        plan.parts.removeLast()
        for i in plan.parts[0].lumps.indices {
            if case .egg(let radius) = plan.parts[0].lumps[i].form { plan.parts[0].lumps[i].form = .egg(radius * 1.25) }
        }
        let shape = PetShape(plan)
        #expect(volume(shape) > volume(try await mold().shape))
        #expect(shape.influences.allSatisfy { abs($0.weights.sum() - 1) < 0.001 })
        // 曲げたときの肉づきの直しは、わずかなずれに収まる
        #expect(shape.fit(.sit).allSatisfy { simd_length($0.move) < 0.05 && simd_length($0.tilt).isFinite })
    }

    // MARK: - 姿勢と動き

    @Test(arguments: [PetPose.stand, .sit, .loaf, .curl, .crouch, .stretch, .side, .belly, .stalk, .pin])
    func どの姿勢でも足が決めた所に届く(pose: PetPose) {
        let frame = PetFrame(pose, .cat)
        for i in 0..<4 { #expect(simd_distance(frame.positions[PetPlan.Bones.leg(i, 3)], pose.feet[i].at) < 0.004) }
    }

    @Test(arguments: [Float(0.5), 1.1])
    func 歩いている間は着いた足が床の上を滑らない(speed: Float) {
        var motion = PetMotion(.cat, stand: .stand, pose: .stand, size: 1, place: .zero, yaw: 0)
        motion.walk(along: [[0, 0.9], [0.9, 1.4]], facing: 0, speed: speed)
        func feet() -> [SIMD3<Float>] {
            let spin = simd_quatf(angle: motion.yaw, axis: [0, 1, 0])
            return motion.pose.feet.map { motion.place + spin.act($0.at) }
        }
        // 着いているときの足首の高さ。少しでも浮けば、運んでいる途中
        let floor = PetPose.stand.feet[0].at.y + 0.00001
        var before = feet(), slid: Float = 0, count = 0
        while motion.isBusy, count < 1200 {
            motion.tick(1 / 60)
            let now = feet()
            for (a, b) in zip(before, now) where max(a.y, b.y) < floor { slid = max(slid, simd_distance(a, b)) }
            (before, count) = (now, count + 1)
        }
        #expect(slid < 0.0001)
        #expect(simd_distance(motion.place, [0.9, 0, 1.4]) < 0.03)
        #expect(abs(PetMotion.wrapped(motion.yaw)) < 0.05)
    }

    /// 1コマが短いほど、回り始めが遅い
    @Test(arguments: [Float(30), 60, 120]) func わずかな向き直しも途中でやめない(rate: Float) {
        for yaw in [Float(0.13), 0.2, -0.4, 2] {
            var motion = PetMotion(.cat, stand: .stand, pose: .stand, size: 1, place: .zero, yaw: 0)
            motion.walk(along: [.zero], facing: yaw, speed: 0)
            for _ in 0..<Int(rate) * 6 where motion.isBusy { motion.tick(1 / rate) }
            #expect(!motion.isBusy && abs(PetMotion.wrapped(motion.yaw - yaw)) < 0.12)
        }
    }

    @Test func どの姿勢からどの姿勢へも途切れずに移る() {
        for from in CatMoves.Posture.allCases {
            for to in CatMoves.Posture.allCases where from != to {
                let start = from.pose, end = to.pose
                var motion = PetMotion(.cat, stand: .stand, pose: start, size: 1, place: .zero, yaw: 0), before = start.values, jump: Float = 0
                motion.play(CatMoves.keys(from: from, to: to))
                for _ in 0..<1200 where motion.isBusy {
                    motion.tick(1 / 60)
                    jump = max(jump, zip(before, motion.pose.values).map { abs($0 - $1) }.max() ?? 0)
                    before = motion.pose.values
                }
                #expect(!motion.isBusy && jump < 0.14)
                #expect(zip(end.values, motion.pose.values).allSatisfy { abs($0 - $1) < 0.02 })
            }
        }
    }

    // MARK: - 道のり

    /// 形違いの家具は、大きさも乗れる面も違う。どの家具も `variant` 番目の形に替えて、すべての形を確かめる
    @Test(arguments: RoomLayout.Preset.allCases, 0..<8) func 家具と間仕切りをよけて歩く(preset: RoomLayout.Preset, variant: Int) {
        #expect(FurnitureKind.allCases.allSatisfy { $0.family.variants.count <= 8 }, "形を足したら、試す数も増やす")
        var layout = preset.layout
        for i in layout.items.indices {
            let variants = layout.items[i].kind.family.variants
            layout.items[i].kind = variants[variant % variants.count]
            layout.items[i] = layout.settled(layout.items[i], wallSnap: 0)
        }
        let model = RoomStage(layout: layout).model, route = CatRoute(model)
        func isBlocked(_ p: SIMD2<Float>) -> Bool {
            model.furniture.contains { !$0.kind.isFlat && simd_reduce_max(simd_abs($0.local(p.x, p.y)) - $0.kind.footprint / 2) < 0 } || model.fences.contains { $0.contains(p.x, p.y) }
        }
        // 区画の真ん中は家具の中のことが多いので、そのそばの立てる所を結ぶ
        let spots = model.zones.values.compactMap { route.footing(near: [$0.rect.center.x, $0.rect.center.z], within: 1.5) }
        #expect(spots.count == model.zones.count)
        var walked: Float = 0
        for start in spots {
            for goal in spots where goal != start {
                for leg in route.legs(from: start, to: goal) {
                    switch leg {
                    case .leap(let p): #expect(p == goal || route.ground(at: [p.x, p.z]) != nil, "\(start) → \(goal)")
                    case .walk(let path):
                        for (a, b) in zip(path, path.dropFirst()) {
                            walked += simd_distance(a, b)
                            #expect(!stride(from: Float(0), through: 1, by: 0.1).contains { isBlocked(a + (b - a) * $0) }, "\(start) → \(goal)")
                        }
                    }
                }
            }
        }
        #expect(walked > 5)
    }

    @Test func 猫が立つのは空いた床か柔らかい家具の上だけ() {
        let model = RoomStage(layout: .initial).model, route = CatRoute(model), b = model.bounds
        var beds = 0
        for x in stride(from: b.minX - 0.3, through: b.maxX + 0.3, by: 0.15) {
            for z in stride(from: b.minZ - 0.3, through: b.maxZ + 0.3, by: 0.15) {
                guard let y = route.ground(at: [x, z]) else { continue }
                #expect(b.contains(x, z))
                guard y > RoomModel.floorHeight + 0.05 else { continue }
                beds += 1
                #expect(model.furniture.contains { $0.kind.family.spec.catSits && $0.surfaceHeight(x, z) == y })
            }
        }
        #expect(beds > 0)
        // 間仕切りの向こうは見通せない
        for fence in model.fences {
            let c = fence.center, isAlongX = fence.width > fence.depth, off: SIMD2<Float> = isAlongX ? [0, 0.4] : [0.4, 0]
            #expect(!route.sees([c.x, c.z] + off, from: [c.x, c.z] - off, on: RoomModel.floorHeight))
        }
        // 部屋の外を指しても、近くの立てる所を返す
        let foot = route.footing(near: [b.maxX + 0.2, 0], within: 1.5)
        #expect(foot.map { b.contains($0.x, $0.z) } == true)
    }

    // MARK: - 獲物をねらう

    @Test func 離れていれば追い届く所ではねらってから飛びつく() {
        var hunt = CatHunt()
        func step(_ prey: SIMD2<Float>) -> CatHunt.Step { hunt.next(from: .zero, yaw: 0, prey: prey, isSafe: true) }
        #expect(step([0, 2]) == .run)
        #expect(step([0.7, 0]) == .face(atan2(0.7, 0)))
        #expect([step([0, 0.7]), step([0, 0.7])] == [.stalk, .pounce])
        // 間を遮る物があれば、近くても回り込む
        #expect(hunt.next(from: .zero, yaw: 0, prey: [0, 0.3], isOpen: false, isSafe: true) == .run)
        // ねらっている間に逃げられたら、追いかけてから、ねらい直す
        #expect([step([0, 0.7]), step([0, 1.5]), step([0, 0.7])] == [.stalk, .run, .stalk])
    }

    @Test func 目の前の獲物は前足ではたき続けたあと飛びつく() {
        var hunt = CatHunt()
        let steps = (0..<5).map { _ in hunt.next(from: .zero, yaw: 0, prey: [0, 0.3], isSafe: true) }
        #expect(steps == [.swipe, .swipe, .swipe, .stalk, .pounce])
    }

    @Test func 動かない獲物には飽きて動き出せばまた追う() {
        var hunt = CatHunt()
        for _ in 0..<3 { hunt.catchPrey(at: [0, 0.6]) }
        #expect(hunt.next(from: .zero, yaw: 0, prey: [0, 0.6], isSafe: true) == .watch)
        #expect(hunt.next(from: .zero, yaw: 0, prey: [0.2, 0.9], isSafe: true) == .stalk)
    }

    @Test func 掃除の道具に近づかれたら下がる() {
        var hunt = CatHunt()
        #expect(hunt.next(from: .zero, yaw: 0, prey: [0, 0.2], isSafe: false) == .dodge)
        #expect(hunt.next(from: .zero, yaw: 0, prey: [0, 0.2], isSafe: true) == .swipe)
    }

    @Test func 眠っていても夜になれば起きて走り出す() async {
        let stage = RoomStage(layout: .initial, catKind: .orange)
        var hour = 13.0
        stage.hour = { hour }
        stage.showLive()
        await stage.cat.prepare()
        stage.settle()
        func pass(_ seconds: Int, until isDone: () -> Bool) -> Bool {
            for _ in 0..<seconds * 20 where !isDone() { stage.tick(1 / 20) }
            return isDone()
        }
        #expect(pass(30) { stage.cat.posture == .curl })
        hour = 21
        #expect(pass(30) { simd_distance(stage.cat.entity.position, stage.cat.home) > 0.8 })
    }

    /// 家具に囲まれた居場所からも、家具の中に着かずに出て、帰ってこられるか
    @Test(arguments: AreaKind.allCases) func どの居場所からも走り回れる(kind: AreaKind) {
        let stage = RoomStage(layout: .initial)
        stage.dirtiness = { $0 == kind ? 0 : 0.6 }
        stage.showLive()
        stage.settle()
        let route = CatRoute(stage.model), home = stage.cat.home, spots = route.rounds(from: [home.x, home.z], 3)
        #expect(spots.count == 3)
        for (from, to) in zip([home] + spots, spots + [home]) {
            for case .leap(let p) in route.legs(from: from, to: to) { #expect(p == home || route.ground(at: [p.x, p.z]) != nil, "\(from) → \(to)") }
        }
    }

    /// 綺麗になっていく所と、いま綺麗な所とで行き先を取り合うと、終わるまで向かい始めない
    @Test func 片付け終わる所へは迷わず一度だけ向かう() throws {
        let stage = RoomStage(layout: .initial), rect = try #require(stage.model.zones[.floor]?.rect)
        var levels: [AreaKind: Double] = [.bed: 0]
        stage.dirtiness = { levels[$0] ?? 0.6 }
        stage.onCleaned = { levels[$0] = 0 }
        stage.showLive()
        stage.settle()
        var home = stage.cat.home, moves: [Int] = [], end: Int?
        #expect(!rect.contains(home.x, home.z))
        stage.sweep(.floor, duration: 1)
        for tick in 0..<100 {
            stage.tick(1 / 20)
            if stage.cat.home != home {
                home = stage.cat.home
                moves.append(tick)
            }
            if levels[.floor] == 0, end == nil { end = tick }
        }
        #expect(moves.count == 1 && rect.contains(home.x, home.z))
        #expect(try #require(moves.first) < #require(end))
    }

    // MARK: - 居場所と画面の行き来

    /// 居場所で待つ猫のいる部屋。`clean` がいちばん綺麗
    private func live(clean: AreaKind, _ levels: @escaping () -> [AreaKind: Double] = { [:] }) async -> RoomStage {
        let stage = RoomStage(layout: .initial, catKind: .orange)
        stage.setViewSize(CGSize(width: 402, height: 874), sidePanel: 0)
        stage.dirtiness = { levels()[$0] ?? ($0 == clean ? 0 : 0.6) }
        stage.showLive()
        await stage.cat.prepare()
        stage.settle()
        for _ in 0..<20 { stage.tick(1 / 20) }
        return stage
    }

    @Test func なで続けるとおなかを見せやめると座り直す() async {
        let stage = await live(clean: .bed), cat = stage.cat
        func pass(_ seconds: Int, isStroking: Bool, until posture: Cat.Posture) {
            for _ in 0..<seconds * 20 where cat.posture != posture {
                if isStroking { cat.stroke() }
                stage.tick(1 / 20)
            }
            #expect(cat.posture == posture)
        }
        pass(12, isStroking: true, until: .belly)
        pass(15, isStroking: false, until: .sit)
    }

    @Test func 真夜中に開くともう眠っている() async {
        let stage = RoomStage(layout: .initial)
        stage.hour = { 2 }
        stage.showLive()
        await stage.cat.prepare()
        // `settle` は猫を座らせるので、アプリを開いたときと同じように進める
        for _ in 0..<20 { stage.tick(1 / 20) }
        #expect(stage.cat.entity.isEnabled && stage.cat.posture == .curl)
    }

    @Test func 動きを減らす設定なら掃除の道具を追わない() async {
        let stage = await live(clean: .bed)
        stage.reduceMotion = true
        stage.beginSession(.floor)
        for tick in 0..<300 {
            if tick % 50 == 0 { stage.advanceSession(stroke: tick / 50 + 1, of: 20) }
            stage.tick(1 / 20)
            #expect(!stage.cat.isAway)
        }
        stage.endSession()
    }

    @Test func 動きを減らす設定なら猫じゃらしも目で追うだけ() async {
        let stage = await live(clean: .bed), home = stage.cat.home
        stage.reduceMotion = true
        stage.takeOutWand()
        stage.wand.isHeld = true
        for tick in 0..<200 {
            stage.wand.aim = home + [tick / 50 % 2 == 0 ? 0.5 : -0.5, 0.1, 0.4]
            stage.tick(1 / 20)
            #expect(!stage.cat.isAway && simd_distance(stage.cat.entity.position, home) < 0.05)
        }
    }

    /// 猫じゃらしは、画面のどこを指しても部屋の中の、物に埋もれない高さにいる
    @Test func 猫じゃらしは壁の外にも家具の中にも入らない() async {
        let stage = await live(clean: .bed), b = stage.model.bounds
        stage.takeOutWand()
        for _ in 0..<20 { stage.tick(1 / 20) }
        for x in stride(from: 0, through: 402, by: 67) {
            for y in stride(from: 120, through: 760, by: 80) {
                stage.moveWand(to: CGPoint(x: x, y: y))
                let aim = stage.wand.aim
                #expect(b.contains(aim.x, aim.z) && aim.y > stage.model.top(aim.x, aim.z), "\(x), \(y)")
            }
        }
    }

    @Test func つかまれた猫じゃらしは大きく引くと抜ける() async throws {
        let stage = await live(clean: .bed), cat = stage.cat
        stage.takeOutWand()
        stage.wand.isHeld = true
        for _ in 0..<800 where cat.grip == nil { stage.tick(1 / 20) }
        let grip = try #require(cat.grip)
        stage.wand.aim = grip + [0.3, 0, 0]
        stage.tick(1 / 20)
        #expect(cat.grip != nil)
        stage.wand.aim = grip + [0.6, 0, 0]
        stage.tick(1 / 20)
        #expect(cat.grip == nil)
    }

    @Test func 歩いてきた猫をなで続けてもおなかを見せたままでいる() async {
        let stage = await live(clean: .bed), cat = stage.cat
        stage.sendCat(to: .floor)
        var shown: Float = 0
        for _ in 0..<600 {
            if cat.posture != .belly, shown == 0 { cat.stroke() }
            stage.tick(1 / 20)
            if cat.posture == .belly { shown += 1 / 20 } else if shown > 0 { break }
        }
        #expect(shown > 4)
    }

    @Test func 寄っている間は動かず離れてから次の居場所へ向かう() async {
        var levels: [AreaKind: Double] = [:]
        let stage = await live(clean: .bed) { levels }
        stage.move(to: .cat)
        let home = stage.cat.home
        levels = [.bed: 0.6, .floor: 0]
        for _ in 0..<60 { stage.tick(1 / 20) }
        #expect(stage.cat.home == home)
        stage.move(to: .overview)
        for _ in 0..<60 { stage.tick(1 / 20) }
        #expect(stage.cat.home != home)
    }

    @Test func 走り回る猫に寄ると切り上げて帰る間も映し続ける() async {
        let stage = await live(clean: .bed), cat = stage.cat
        cat.dash(over: CatRoute(stage.model))
        for _ in 0..<300 where simd_distance(cat.entity.position, cat.home) < 1 { stage.tick(1 / 20) }
        #expect(cat.isDashing)
        stage.petCat()
        stage.move(to: .cat)
        #expect(!cat.isDashing)
        var ticks = 0
        while ticks < 160, simd_distance(cat.entity.position, cat.home) > 0.05 {
            stage.tick(1 / 20)
            ticks += 1
            let seen = stage.rig.goal.target, place = cat.entity.position
            #expect(hypot(seen.x - place.x, seen.z - place.z) < 0.01)
        }
        #expect(ticks < 160)
    }

    @Test func どこも汚れた部屋では模様替えを終えても居場所を変えない() async {
        let stage = await live(clean: .bed) { Dictionary(uniqueKeysWithValues: AreaKind.allCases.map { ($0, 0.6) }) }
        let home = stage.cat.home
        stage.isRemodeling = true
        for _ in 0..<40 { stage.tick(1 / 20) }
        stage.isRemodeling = false
        for _ in 0..<40 {
            stage.tick(1 / 20)
            #expect(stage.cat.home == home)
        }
    }

    @Test func 姿が消えたらなでるのも終わる() async {
        let stage = await live(clean: .bed)
        stage.move(to: .garage)
        for _ in 0..<20 {
            stage.cat.stroke()
            stage.tick(1 / 20)
        }
        stage.tick(1 / 20)
        #expect(!stage.cat.isStroked)
    }

    @Test func 模様替えのあとは歩いていた途中からではなく居場所に現れる() async {
        let stage = await live(clean: .bed), cat = stage.cat, home = cat.home
        cat.dash(over: CatRoute(stage.model))
        for _ in 0..<300 where simd_distance(cat.entity.position, home) < 0.6 { stage.tick(1 / 20) }
        #expect(simd_distance(cat.entity.position, home) >= 0.6)
        stage.isRemodeling = true
        for _ in 0..<40 { stage.tick(1 / 20) }
        #expect(!cat.entity.isEnabled)
        stage.isRemodeling = false
        for _ in 0..<4 { stage.tick(1 / 20) }
        #expect(cat.entity.isEnabled && simd_distance(cat.entity.position, home) < 0.01)
    }

    @Test func 歩く地図は使い回し間取りが変わるときだけ作り直す() async {
        let stage = await live(clean: .bed)
        stage.sendCat(to: .floor)
        for _ in 0..<3 { stage.tick(1 / 20) }
        #expect(stage.corner.ground != nil)
        // 模様替えの間は家具が動くので、前の地図では家具を突き抜ける
        stage.isRemodeling = true
        stage.tick(1 / 20)
        #expect(stage.corner.ground == nil)
    }

    @Test func 猫じゃらしの形は初めて出すときに1度だけ作る() async {
        let stage = await live(clean: .bed)
        #expect(stage.wand.entity.children.isEmpty)
        for _ in 0..<2 {
            stage.takeOutWand()
            #expect(stage.wand.entity.children.count == 2)
            stage.move(to: .cat)
        }
    }

    /// 道具のそばへ来て、道具の下には入らないか。動きに偶然が混ざるので、割合で見る
    @Test func 掃除中は道具にじゃれても重ならない() async {
        let stage = RoomStage(layout: .initial)
        stage.dirtiness = { $0 == .bed ? 0 : 0.6 }
        stage.showLive()
        await stage.cat.prepare()
        stage.settle()
        for kind in [AreaKind.floor, .kitchen] {
            var hidden = 0, near = 0
            stage.beginSession(kind)
            for tick in 0..<700 {
                if tick % 50 == 0 { stage.advanceSession(stroke: tick / 50 + 1, of: 20) }
                stage.tick(1 / 20)
                let cat = stage.cat.entity.position, tool = stage.toolBody.position
                let away = hypot(cat.x - tool.x, cat.z - tool.z)
                hidden += away < 0.30 ? 1 : 0
                near += away < 1.2 ? 1 : 0
            }
            #expect(hidden < 70, "\(kind)")
            #expect(near > 200, "\(kind)")
            stage.endSession()
        }
    }

    /// 部屋ごと動かして確かめる。体の用意に時間がかかるので、1度の用意でまとめて見る
    @Test func どの場所の猫じゃらしも捕まえてしまうと居場所へ帰る() async throws {
        let stage = RoomStage(layout: .initial), model = stage.model
        stage.dirtiness = { $0 == .bed ? 0 : 0.6 }
        stage.setViewSize(CGSize(width: 402, height: 874), sidePanel: 0)
        stage.showLive()
        await stage.cat.prepare()
        stage.settle()
        func pass(_ seconds: Float, until isDone: () -> Bool) {
            var left = seconds
            while left > 0, !isDone() {
                stage.tick(1 / 20)
                left -= 1 / 20
            }
        }
        var caught = 0
        let touch = stage.cat.onTouch
        stage.cat.onTouch = {
            if case .caught = $0 { caught += 1 }
            touch($0)
        }
        stage.takeOutWand()
        stage.wand.isHeld = true
        let route = CatRoute(model), bed = try #require(model.furniture.first { $0.kind == .bed })
        // 回る順番で、猫の立つ所が変わる。お風呂から始めると、構えた所からは飛びつけず、移り直しが要る
        let zones = model.zones.sorted { $0.key.rawValue < $1.key.rawValue }.map(\.value.rect.center)
        var places = zones.compactMap { route.footing(near: [$0.x, $0.z], within: 1.2) }
        // ベッドの真ん中と、足元の縁
        places += [Float(0), 0.46].map { bed.home + bed.facing.act([0, 0, bed.kind.footprint.y * $0]) }
        for place in places {
            stage.wand.aim = [place.x, model.top(place.x, place.z) + 0.10, place.z]
            caught = 0
            pass(40) { caught > 0 }
            #expect(caught > 0, "\(place)")
        }
        stage.move(to: .cat)
        pass(20) { !stage.cat.isAway && simd_distance(stage.cat.entity.position, stage.cat.home) < 0.05 }
        #expect(!stage.cat.isAway && simd_distance(stage.cat.entity.position, stage.cat.home) < 0.05)
    }

    // MARK: - 過ごし方

    @Test func 時刻で過ごし方が変わる() {
        let periods = [0, 4.9, 5, 9.9, 10, 15.9, 16, 18.9, 19, 23.9].map { CatHabit.Period(hour: $0) }
        #expect(periods == [.midnight, .midnight, .morning, .morning, .day, .day, .evening, .evening, .night, .night])
        for kind in CatKind.allCases {
            let habits = [2, 7, 12, 17, 21].map { CatHabit(kind, hour: $0) }
            #expect(habits.allSatisfy { $0.loafAfter < $0.sleepAfter })
            // 走り回るのは、夜だけ
            #expect(habits.dropLast().allSatisfy { $0.dashAfter == nil })
            // 香箱を組む前に走り出す
            #expect((habits[4].dashAfter ?? 0) < habits[4].loafAfter)
        }
    }

    /// 猫を選ぶ画面の説明（`Copy.catNature`）と、実際の動きをそろえる
    @Test func 性格の説明どおりに過ごす() {
        let habits = Dictionary(uniqueKeysWithValues: CatKind.allCases.map { ($0, CatHabit($0, hour: 21)) })
        let belly = CatKind.allCases.sorted { habits[$0]!.bellyAfter < habits[$1]!.bellyAfter }
        #expect(belly.first == .orange && belly.last == .calico)
        #expect(CatKind.allCases.filter { habits[$0]!.dashAfter == nil } == [.tortoiseshell])
        #expect(CatKind.allCases.min { habits[$0]!.dashAfter ?? .infinity < habits[$1]!.dashAfter ?? .infinity } == .brownTabby)
        let wiggles = habits.mapValues(\.wiggles), most = wiggles.values.max(), fewest = wiggles.values.min()
        #expect(Set(wiggles.filter { $0.value == most }.keys) == [.white, .silverTabby])
        #expect(Set(wiggles.filter { $0.value == fewest }.keys) == [.tuxedo])
        #expect(Set(CatKind.allCases.map(Copy.catNature)).count == 10)
    }

    // MARK: - 柄

    @Test func 柄は10種で見た目の値が重ならない() async throws {
        let shape = try await mold().shape, looks = CatKind.allCases.map { CatCoat.of($0).look(on: shape) }
        #expect(looks.count == 10)
        for (i, a) in looks.enumerated() {
            #expect(a.hairs.count == shape.positions.count && a.hairs.allSatisfy { $0.white.isFinite && $0.mark.isFinite && $0.length > 0 })
            for b in looks.dropFirst(i + 1) { #expect(a.palette.base != b.palette.base || a.palette.mark != b.palette.mark) }
        }
        #expect(Set(CatKind.allCases.map(Copy.cat)).count == 10)
    }

    @Test func 選んだ猫を覚えておき通知は組み直さない() {
        let defaults = emptyDefaults(), settings = SettingsStore(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }
        #expect(settings.cat == .grayWhite)
        settings.cat = .calico
        #expect(SettingsStore(defaults: defaults).cat == .calico)
        #expect(changes == 0)
        // 知らない柄の名前が残っていても、開ける
        defaults.set("unknown", forKey: "cat")
        #expect(SettingsStore(defaults: defaults).cat == .grayWhite)
    }

    @Test func 猫を選んでいる間は家具を元に戻さない() throws {
        let settings = SettingsStore(defaults: emptyDefaults()), hand = Hand()
        let store = try RoomStore(repository: InMemoryRoomRepository(SumicaTests.room()), settings: settings, clock: hand.clock)
        let model = RemodelViewModel(room: store, settings: settings, stage: RoomStage(layout: .initial))
        model.begin()
        model.add(.sofa)
        #expect(model.canUndo)
        model.setTool(.cat)
        #expect(!model.canUndo)
        model.choose(.siamese)
        #expect(settings.cat == .siamese)
        model.setTool(.furniture)
        #expect(model.canUndo)
    }
}
