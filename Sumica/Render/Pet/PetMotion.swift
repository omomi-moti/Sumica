import Foundation
import simd

/// 体の動かし役。姿勢をつなぐ動き（`PetClip`）と歩き（`PetStride`）を切り替え、
/// どの瞬間に切り替わっても、体の位置と速さが飛ばないようにする
nonisolated struct PetMotion {
    private let plan: PetPlan
    /// 型からの大きさ
    let size: Float
    /// 部屋の中の居場所と向き
    private(set) var place: SIMD3<Float>, yaw: Float
    private(set) var pose: PetPose
    /// 歩いて進む速さ。止まっていれば 0
    private(set) var speed: Float = 0

    private enum Mode {
        case still
        case clip(PetClip, Float)
        case walk(PetStride, Trip)
    }
    /// 歩く道
    private struct Trip {
        var path: [SIMD2<Float>], facing: Float?, speed: Float
        var next = 0
    }

    private let stand: PetPose
    private var mode = Mode.still
    /// 切り替えたときのずれと、その速さ。すぐに消えていく
    private var gap: [Float], drift: [Float]
    /// いまの姿勢の、変わる速さ
    private var rates: [Float]
    private var turning: Float = 0

    init(_ plan: PetPlan, stand: PetPose, pose: PetPose, size: Float, place: SIMD3<Float>, yaw: Float) {
        (self.plan, self.stand, self.pose, self.size, self.place, self.yaw) = (plan, stand, pose, size, place, yaw)
        let none = [Float](repeating: 0, count: pose.values.count)
        (gap, drift, rates) = (none, none, none)
    }

    /// 跳んでいる途中なら、着く所
    var destination: SIMD3<Float> { if case .clip(let clip, _) = mode, let flight = clip.flight { flight.to } else { place } }
    var isBusy: Bool { if case .still = mode { false } else { true } }
    var isWalking: Bool { if case .walk = mode { true } else { false } }
    var isFlying: Bool { if case .clip(let clip, _) = mode { clip.flight != nil } else { false } }

    /// 跳んでいる途中の進み具合。踏み切って 0、着いて 1 を超える
    var flight: Float? {
        guard case .clip(let clip, let time) = mode, let flight = clip.flight else { return nil }
        return (time - flight.start) / (flight.end - flight.start)
    }

    // MARK: - 動きを始める

    /// 決まった姿勢を順に通る。終わると、最後の姿勢のまま止まる
    mutating func play(_ keys: [PetClip.Key], flight: PetClip.Flight? = nil) {
        (speed, turning) = (0, 0)
        mode = .clip(PetClip(from: pose, keys, flight: flight), 0)
        carry()
    }

    /// 道に沿って歩き、着いたら `facing` を向いて止まる
    mutating func walk(along path: [SIMD2<Float>], facing: Float?, speed: Float) {
        guard let last = path.last else { return }
        let trip = Trip(path: path, facing: facing, speed: speed)
        if case .walk(let stride, _) = mode {
            mode = .walk(stride, trip)
            return
        }
        let first = path.first { simd_distance($0, [place.x, place.z]) > 0.05 } ?? last
        let aim = simd_distance(first, [place.x, place.z]) > 0.05 ? atan2(first.x - place.x, first.y - place.z) : facing ?? yaw
        mode = .walk(PetStride(from: pose, stand: stand, size: size, place: place, yaw: yaw, turning: Self.wrapped(aim - yaw)), trip)
        carry()
    }

    /// 動きを挟まずに、その場所にいることにする
    mutating func put(_ pose: PetPose, at place: SIMD3<Float>, yaw: Float) {
        self = PetMotion(plan, stand: stand, pose: pose, size: size, place: place, yaw: yaw)
    }

    /// 切り替わる前の位置と速さを、次の動きへ引き継ぐ
    private mutating func carry() {
        let next = target.values, now = pose.values
        // 足の位置は、つねに動きの側で決める。ずれを足すと床を滑る
        for i in gap.indices where !PetPose.isFootPlace(i) { (gap[i], drift[i]) = (now[i] - next[i], rates[i]) }
    }

    // MARK: - 進める

    mutating func tick(_ dt: Float) {
        guard dt > 0 else { return }
        let before = pose.values
        switch mode {
        case .still: break
        case .clip(let clip, let time):
            let now = min(time + dt, clip.length)
            if let flight = clip.flight { place = flight.place(at: now) }
            mode = .clip(clip, now)
        case .walk(var stride, var trip):
            travel(dt, &trip)
            stride.tick(dt, place: place, yaw: yaw, speed: speed, turning: turning)
            mode = .walk(stride, trip)
        }

        var values = target.values
        let hold: Float = 11, fade = exp(-hold * dt)
        for i in values.indices {
            let pull = drift[i] + hold * gap[i]
            gap[i] = (gap[i] + pull * dt) * fade
            drift[i] = (drift[i] - hold * pull * dt) * fade
            values[i] += gap[i]
        }
        pose.values = values
        for i in rates.indices { rates[i] += ((values[i] - before[i]) / dt - rates[i]) * 0.6 }

        switch mode {
        case .clip(let clip, let time) where time >= clip.length: rest(clip.pose(at: clip.length))
        case .walk(let stride, let trip) where hasArrived(trip) && stride.isSettled(place: place, yaw: yaw):
            speed = 0
            turning = 0
            rest(stride.pose(place: place, yaw: yaw, turning: 0))
        default: break
        }
    }

    /// 着いて、向き終えて、止まった。向きも見ないと、回り始めの遅い間を、向き終えたと取り違える
    private func hasArrived(_ trip: Trip) -> Bool {
        trip.next >= trip.path.count && speed < 0.02 && abs(turning) < 0.06 && abs(Self.wrapped((trip.facing ?? yaw) - yaw)) < 0.1
    }

    private var resting: PetPose?

    private mutating func rest(_ pose: PetPose) {
        resting = pose
        mode = .still
    }

    /// 引き継いだずれを足す前の姿勢
    private var target: PetPose {
        switch mode {
        case .still: resting ?? pose
        case .clip(let clip, let time): clip.pose(at: time)
        case .walk(let stride, _): stride.pose(place: place, yaw: yaw, turning: turning)
        }
    }

    /// 道の少し先を見ながら進む。曲がりが急なら、先に体の向きを変える
    private mutating func travel(_ dt: Float, _ trip: inout Trip) {
        let here = SIMD2(place.x, place.z)
        while trip.next < trip.path.count {
            let isLast = trip.next == trip.path.count - 1
            if simd_distance(trip.path[trip.next], here) < (isLast ? 0.03 : 0.14) * size { trip.next += 1 } else { break }
        }
        var wanted: Float = 0, aim = trip.facing ?? yaw
        if trip.next < trip.path.count {
            let way = trip.path[trip.next] - here
            aim = atan2(way.x, way.y)
            var left = simd_length(way)
            for i in trip.path.indices.dropFirst(trip.next + 1) { left += simd_distance(trip.path[i], trip.path[i - 1]) }
            // 着く手前で足をゆるめる
            let ahead = max(0, cos(Self.wrapped(aim - yaw)))
            wanted = min(trip.speed, (2 * 0.9 * left).squareRoot() * 0.8, left * 3.2 + 0.02) * ahead * ahead
        }
        let off = Self.wrapped(aim - yaw), quickest: Float = 2.6 + 0.8 * speed
        let spin = min(max(off * 5, -quickest), quickest)
        turning += (spin - turning) * (1 - exp(-dt * 9))
        let change = wanted - speed
        speed += min(max(change, -2.4 * dt), 1.5 * dt)
        yaw += turning * dt
        place += SIMD3(sin(yaw), 0, cos(yaw)) * speed * dt
    }

    static func wrapped(_ angle: Float) -> Float { atan2(sin(angle), cos(angle)) }
}
