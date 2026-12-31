import simd

/// 猫の、姿勢から姿勢への移り方
nonisolated enum CatMoves {
    typealias Key = PetClip.Key

    /// 落ち着ける姿勢
    enum Posture: CaseIterable {
        case stand, sit, loaf, curl
        /// あおむけで、おなかを見せる
        case belly

        var pose: PetPose {
            switch self {
            case .stand: .stand
            case .sit: .sit
            case .loaf: .loaf
            case .curl: .curl
            case .belly: .belly
            }
        }
    }

    /// 無理のない順に姿勢をたどる
    static func keys(from: Posture, to: Posture) -> [Key] {
        switch (from, to) {
        case (.stand, .sit): [Key(after: 0.95, pose: .sit)]
        case (.sit, .stand): [Key(after: 0.75, pose: .stand, order: [0, 1, 2, 3])]
        case (.stand, .loaf): [Key(after: 1.1, pose: .crouch)] + lieDown
        case (.loaf, .stand): getUp + [Key(after: 0.65, pose: .stand, order: [0, 1, 2, 3])]
        case (.sit, .loaf): [Key(after: 0.8, pose: .crouch, order: [0, 1, 2, 3])] + lieDown
        case (.loaf, .sit): getUp + [Key(after: 0.75, pose: .sit)]
        case (.loaf, .curl): rollUp
        case (.curl, .loaf): unroll
        case (.stand, .curl): [Key(after: 1.1, pose: .crouch)] + lieDown + rollUp
        case (.sit, .curl): [Key(after: 0.8, pose: .crouch, order: [0, 1, 2, 3])] + lieDown + rollUp
        case (.curl, .stand): unroll + getUp + [Key(after: 0.65, pose: .stand, order: [0, 1, 2, 3])]
        case (.curl, .sit): unroll + getUp + [Key(after: 0.75, pose: .sit)]
        case (.stand, .belly): [Key(after: 0.75, pose: .crouch)] + flop
        case (.sit, .belly): [Key(after: 0.7, pose: .crouch, order: [0, 1, 2, 3])] + flop
        case (.loaf, .belly): [Key(after: 0.45, pose: .crouch, isAirborne: true)] + flop
        case (.curl, .belly): [Key(after: 0.8, pose: .side, isAirborne: true), Key(after: 0.7, pose: .belly, isAirborne: true)]
        case (.belly, .stand): rise + [Key(after: 0.6, pose: .stand, order: [0, 1, 2, 3])]
        case (.belly, .sit): rise + [Key(after: 0.75, pose: .sit)]
        case (.belly, .loaf): rise + lieDown
        case (.belly, .curl): rise + lieDown + rollUp
        case (.stand, .stand), (.sit, .sit), (.loaf, .loaf), (.curl, .curl), (.belly, .belly): []
        }
    }

    // 寝そべる間は、足が体の下にある。踏み替えず、体と一緒に動かす
    private static let lieDown = [Key(after: 0.8, pose: .loaf, isAirborne: true)]
    private static let getUp = [Key(after: 0.55, pose: .crouch, isAirborne: true)]
    private static let rollUp = [Key(after: 0.8, pose: .tuck, isAirborne: true), Key(after: 0.9, pose: .curl, isAirborne: true)]
    private static let unroll = [Key(after: 0.6, pose: .tuck, isAirborne: true), Key(after: 0.6, pose: .loaf, isAirborne: true)]

    /// 肩から横へ倒れ、そのまま転がっておなかを上にする
    private static let flop = [Key(after: 0.42, pose: .side, isAirborne: true), Key(after: 0.62, pose: .belly, isAirborne: true)]
    private static let rise = [Key(after: 0.55, pose: .side, isAirborne: true), Key(after: 0.55, pose: .crouch, isAirborne: true)]

    // MARK: - ねらって、飛びつく

    /// 身を低くしてねらい、お尻を振る
    static func stalk(wiggles: Int) -> [Key] {
        let shakes = (0..<max(wiggles, 1)).map { i -> Key in
            var p = PetPose.stalk
            let side: Float = i.isMultiple(of: 2) ? 1 : -1
            p.hip.x = 0.020 * side
            p.pelvis.y = -0.22 * side
            p.loin.y = 0.18 * side
            p.tailTip.y = 0.7 * side
            return Key(after: 0.15, pose: p)
        }
        return [Key(after: 0.40, pose: .stalk), Key(after: 0.22, pose: .stalk)] + shakes + [Key(after: 0.10, pose: .stalk)]
    }

    /// 前足で獲物をはたく。`target` は体から見た獲物の位置
    static func swipe(at target: SIMD3<Float>) -> [Key] {
        let i = target.x >= 0 ? 0 : 1, side: Float = i == 0 ? 1 : -1
        let hit = simd_clamp(target, [-0.09, 0.035, 0.150], [0.09, 0.24, 0.245])
        var base = PetPose.stand
        base.hip.y = 0.176
        base.neck.x = -0.05
        base.ears = [-0.2, -0.2]
        // 振りかぶる間、体は反対の足に乗る
        var lift = base
        lift.hip.x = -0.010 * side
        lift.chest.z = 0.10 * side
        lift.feet[i] = .init(at: [hit.x * 0.5 + 0.030 * side, hit.y + 0.085, hit.z * 0.55 + 0.055], heel: -0.9, toe: 0.3, bend: [0.4 * side, -0.3, -1])
        var strike = lift
        strike.hip.z += 0.012
        strike.feet[i] = .init(at: hit, heel: -0.2, toe: -0.35, bend: [0.3 * side, -0.4, -1])
        var follow = strike
        follow.feet[i].at = [hit.x - 0.035 * side, max(hit.y - 0.05, 0.02), hit.z - 0.025]
        return [
            Key(after: 0.20, pose: lift, isAirborne: true), Key(after: 0.09, pose: strike, isAirborne: true),
            Key(after: 0.10, pose: follow, isAirborne: true), Key(after: 0.26, pose: base, isAirborne: true),
        ]
    }
    /// 振り始めてから、当たるまで
    static let strikeAfter: Float = 0.29

    /// 押さえた獲物に、顔を寄せてかじりつく
    static let nibble: [Key] = {
        var bite = PetPose.pin
        bite.neck.x -= 0.18
        bite.head = [-0.95, 0.12, 0.25]
        bite.lid = 0.5
        var tug = bite
        tug.head = [-0.75, -0.14, -0.20]
        tug.hip.z -= 0.006
        let bites = (0..<3).flatMap { _ in [Key(after: 0.16, pose: bite), Key(after: 0.17, pose: tug)] }
        return [Key(after: 0.22, pose: .pin)] + bites + [Key(after: 0.30, pose: .pin)]
    }()

    // MARK: - ひとりのしぐさ

    /// 前足をなめて、顔をぬぐう
    static let groom: [Key] = {
        /// `lick` は舌で押すたびの、頭の動き
        func lift(_ lick: Float) -> PetPose {
            var p = PetPose.sit
            p.feet[0] = .init(at: [0.016, 0.158 + 0.012 * lick, 0.196], heel: -1.05, toe: -0.5, bend: [0.7, -0.3, -0.6])
            p.hip.x = -0.010
            p.neck.x = -0.36
            p.head = [-0.52 + 0.20 * lick, 0.10, 0.10]
            p.lid = 0.62
            return p
        }
        let licks = (0..<4).flatMap { _ in [Key(after: 0.17, pose: lift(1), isAirborne: true), Key(after: 0.21, pose: lift(0), isAirborne: true)] }
        return [Key(after: 0.55, pose: lift(0), isAirborne: true)] + licks + [Key(after: 0.5, pose: .sit, isAirborne: true)]
    }()

    /// 跳び方
    enum Leap {
        /// 移るだけ
        case travel
        /// 前足をそろえて、獲物を押さえる
        case pounce
        /// その場で、この高さまで跳び上がって手を伸ばす
        case jump(Float)
    }

    /// 身をかがめ、後ろ足で蹴って跳び、前足から着く
    static func leap(from: SIMD3<Float>, to: SIMD3<Float>, _ kind: Leap = .travel) -> ([Key], PetClip.Flight) {
        let way = to - from, far = hypot(way.x, way.z), climb = way.y
        var air = min(max(0.24 + 0.16 * far + 0.10 * abs(climb), 0.30), 0.58), rise = 0.10 + 0.10 * far
        let tilt = min(max(climb * 0.55, -0.35), 0.35)
        if case .jump(let height) = kind { (air, rise) = (2 * (2 * height / 9.8).squareRoot(), height) }
        var crouch = PetPose.crouch
        crouch.hip.y = 0.098
        crouch.head.x = min(max(climb * 0.7, -0.3), 0.5)

        // 蹴り出し。後ろ足はまだ床にあり、体が前上へ伸びる
        var kick = PetPose.stand
        kick.hip = [0, 0.205, -0.050]
        kick.pelvis.x = 0.50 + tilt
        (kick.loin.x, kick.ribs.x) = (0.05, -0.05)
        kick.head.x = 0.15 + tilt
        for i in 0..<2 { kick.feet[i] = .init(at: [i == 0 ? 0.030 : -0.030, 0.205, 0.150], heel: -0.9, toe: -0.6, bend: [0, -0.4, -1]) }
        for i in 2..<4 { kick.feet[i].heel = -0.55 }
        kick.tailRoot = [-0.1, 0]
        kick.tailTip = [0.1, 0]

        // 宙。前足を伸ばし、後ろ足を引き寄せる
        var glide = PetPose.stand
        glide.hip = [0, 0.200, -0.100]
        glide.pelvis.x = 0.08 + tilt * 0.5
        glide.ribs.x = -0.08
        glide.tailRoot = [0.55, 0]
        glide.tailTip = [0.9, 0]
        for i in 0..<2 { glide.feet[i] = .init(at: [i == 0 ? 0.030 : -0.030, 0.095, 0.185], heel: 0.5, toe: 0.2, bend: [0, -0.4, -1]) }
        for i in 2..<4 { glide.feet[i] = .init(at: [i == 2 ? 0.040 : -0.040, 0.075, -0.150], heel: 0.9, toe: -0.7, bend: [0, 0, 1]) }

        // 前足が着く
        var touch = PetPose.stand
        touch.hip = [0, 0.232, -0.095]
        touch.pelvis.x = -0.34
        touch.neck.x = 0.30
        touch.tailRoot = [0.9, 0]
        touch.tailTip = [1.3, 0]
        for i in 0..<2 { touch.feet[i].at.z = 0.120 }
        for i in 2..<4 { touch.feet[i] = .init(at: [i == 2 ? 0.040 : -0.040, 0.105, -0.100], heel: 0.9, toe: -0.5, bend: [0, 0, 1]) }

        // 沈んで受け止める
        var sink = PetPose.stand
        sink.hip.y = 0.140
        sink.pelvis.x = 0.10
        sink.ribs.x = -0.06
        for i in 0..<2 { sink.feet[i].at.z = 0.120 }
        for i in 2..<4 { (sink.feet[i].at.z, sink.feet[i].heel) = (-0.090, 0.95) }

        var ready: Float = 0.42, landing = [Key(after: 0.13, pose: sink, isAirborne: true), Key(after: 0.42, pose: .stand, order: [0, 1, 2, 3])]
        let push: Float = 0.15
        switch kind {
        case .travel: break
        case .pounce:
            // ねらっている間に、もう縮こまっている
            ready = 0.10
            crouch = .stalk
            for i in 0..<2 {
                glide.feet[i].at = [i == 0 ? 0.040 : -0.040, 0.135, 0.205]
                touch.feet[i] = PetPose.pin.feet[i]
            }
            landing = [Key(after: 0.16, pose: .pin, isAirborne: true)]
        case .jump:
            ready = 0.34
            kick.pelvis.x += 0.45
            kick.hip.z = -0.075
            glide = .reach
            touch.pelvis.x = 0
            touch.hip = [0, 0.205, -0.100]
        }
        let keys = [
            Key(after: ready, pose: crouch), Key(after: push, pose: kick, isAirborne: true),
            Key(after: air * 0.52, pose: glide, isAirborne: true), Key(after: air * 0.48, pose: touch, isAirborne: true),
        ] + landing
        return (keys, .init(from: from, to: to, start: ready + push * 0.75, end: ready + push + air, rise: rise))
    }

    /// 前足を伸ばして、背中を反らせる
    static let stretch = [Key(after: 0.8, pose: .stretch, order: [0, 1, 2, 3]), Key(after: 0.7, pose: .stretch), Key(after: 0.8, pose: .stand, order: [0, 1, 2, 3])]
}
