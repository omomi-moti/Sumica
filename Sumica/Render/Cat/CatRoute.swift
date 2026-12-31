import Foundation
import simd

/// 猫の道のり。床は物と間仕切りをよけて歩き、乗れる物へは、そばまで行って跳び乗る。
/// 部屋や家具の型は知らず、物の位置と大きさだけを受け取る
struct CatRoute {
    /// 床をふさぐ物。底面は長方形
    struct Block {
        let center: SIMD2<Float>, size: SIMD2<Float>, facing: simd_quatf
        /// 上に乗れる物なら、その位置の面の高さを返す
        var top: ((SIMD2<Float>) -> Float?)?

        /// 底面の縁からの距離。底面の中なら、どちらの向きも負になる
        fileprivate func away(_ p: SIMD2<Float>) -> SIMD2<Float> {
            let q = facing.inverse.act([p.x - center.x, 0, p.y - center.y])
            return simd_abs(SIMD2(q.x, q.z)) - size / 2
        }
    }

    enum Leg {
        case walk([SIMD2<Float>])
        case leap(SIMD3<Float>)
    }

    private static let cell: Float = 0.09
    /// 体の幅の半分と、少しの余裕
    private static let body: Float = 0.13
    /// 床に立ったときの、足元の高さ
    private let floor: Float

    private let origin: SIMD2<Float>, columns: Int, rows: Int
    private var isOpen: [Bool]
    /// 歩いてつながっている床ごとの番号。立てない所は 0
    private var region: [Int]
    /// 番号ごとの、その床の升目
    private var lands: [[Int]] = [[]]
    /// 隣の8つの升への、番号の差と距離
    private let steps: [(offset: Int, length: Float)]
    /// 升目ごとの、隣へ歩けるか。`steps` の順に1ビットずつ
    private var ways: [UInt8]
    /// 乗れる物のすぐそばの、降りにくさ
    private var tight: [Float]
    /// 乗れる物と、床をふさぐ物
    private let beds: [Block], blocks: [Block]
    private let fences: [FloorRect]

    func legs(from start: SIMD3<Float>, to goal: SIMD3<Float>) -> [Leg] {
        if let way = way(from: start, to: goal) { return way }
        // 家具に囲まれた所へは、ベッドやソファを越えて出入りする
        for top in tops(near: start) where ground(at: [goal.x, goal.z]) != nil {
            if let up = way(from: start, to: top), let down = way(from: top, to: goal) { return up + down }
        }
        return hops(from: start, to: goal)
    }

    /// 歩くのと、乗り降りだけで行ける道
    private func way(from start: SIMD3<Float>, to goal: SIMD3<Float>) -> [Leg]? {
        let here = SIMD2(start.x, start.z), there = SIMD2(goal.x, goal.z)
        let isUp = start.y > floor + 0.05, endsUp = goal.y > floor + 0.05
        // 高い所からは、行き先に近い側の床へ下りる。同じ家具の上なら、そのまま跳び移る
        if isUp, endsUp, simd_distance(here, there) < 0.9 { return [.leap(goal)] }
        if !isUp, !endsUp, isOpen[index(here)], isOpen[index(there)], isClear(here, there) { return [.walk([here, there])] }
        // 下りるのは、行き先まで歩ける側
        let foot = isUp ? landing(near: here, toward: there, in: endsUp ? nil : land(at: there)) : here
        guard let foot, let first = opening(near: foot) else { return nil }
        let last = endsUp ? landing(near: there, toward: center(first), in: region[first]) : there
        guard let last, let path = path(from: first, to: last, start: isUp ? nil : here) else { return nil }
        var legs: [Leg] = isUp ? [.leap([center(first).x, floor, center(first).y])] : []
        if path.count > 1 { legs.append(.walk(path)) }
        return endsUp ? legs + [.leap(goal)] : legs
    }

    /// ベッドやソファの上の、乗れる所。近い順
    private func tops(near p: SIMD3<Float>) -> [SIMD3<Float>] {
        beds.flatMap { bed in
            [Float(0), 0.3, -0.3].compactMap { part -> SIMD3<Float>? in
                let off = bed.facing.act([0, 0, bed.size.y * part]), p = bed.center + [off.x, off.z]
                return ground(at: p).map { [p.x, $0, p.y] }
            }
        }.sorted { simd_distance($0, p) < simd_distance($1, p) }
    }

    /// 歩ける道がないときは、短く跳ねて越えていく。途中で降りるのは、立てる所だけ
    private func hops(from start: SIMD3<Float>, to goal: SIMD3<Float>) -> [Leg] {
        let count = max(1, Int((simd_distance(SIMD2(start.x, start.z), SIMD2(goal.x, goal.z)) / 0.9).rounded(.up)))
        let stops = (1..<count).compactMap { i in
            let p = start + (goal - start) * (Float(i) / Float(count))
            return footing(near: [p.x, p.z], within: 0.45)
        }
        return (stops + [goal]).map { .leap($0) }
    }

    init(bounds b: FloorRect, blocks: [Block], fences: [FloorRect], floor: Float) {
        (self.blocks, self.fences, self.floor) = (blocks, fences, floor)
        beds = blocks.filter { $0.top != nil }
        origin = [b.minX, b.minZ]
        columns = Int(b.width / Self.cell) + 1
        rows = Int(b.depth / Self.cell) + 1
        let count = columns * rows
        steps = [(-columns - 1, 1.414), (-columns, 1), (-columns + 1, 1.414), (-1, 1), (1, 1), (columns - 1, 1.414), (columns, 1), (columns + 1, 1.414)]
        isOpen = [Bool](repeating: false, count: count)
        region = [Int](repeating: 0, count: count)
        ways = [UInt8](repeating: 0, count: count)
        tight = [Float](repeating: 0, count: count)
        // 壁ぎわの升は、必ずふさがる。このあと隣の升を見ても、部屋の外へはみ出さない
        for i in isOpen.indices {
            let p = center(i)
            isOpen[i] = p.x > b.minX + Self.body && p.x < b.maxX - Self.body && p.y > b.minZ + Self.body && p.y < b.maxZ - Self.body
        }
        for block in blocks {
            // 斜めに置いた物も収まる広さだけを調べる
            let around = simd_length(block.size) / 2, near: Float = 0.32
            for i in cells(around: block.center, within: .init(repeating: around + near)) where isOpen[i] {
                let gap = simd_length(simd_max(block.away(center(i)), .zero))
                if gap < Self.body { isOpen[i] = false }
                if block.top != nil { tight[i] = max(tight[i], (near - gap) * 4) }
            }
        }
        for fence in fences {
            let middle = SIMD2(fence.center.x, fence.center.z), half = SIMD2(fence.width, fence.depth) / 2
            for i in cells(around: middle, within: half + Self.body) {
                let away: SIMD2<Float> = simd_abs(center(i) - middle) - half
                if simd_length(simd_max(away, .zero)) < Self.body { isOpen[i] = false }
            }
        }
        for i in isOpen.indices where isOpen[i] {
            for (bit, step) in steps.enumerated() where isOpen[i + step.offset] {
                // 角をかすめて通らない
                let row = step.offset > 1 ? columns : step.offset < -1 ? -columns : 0
                if isOpen[i + row], isOpen[i + step.offset - row] { ways[i] |= 1 << bit }
            }
        }
        for i in isOpen.indices where isOpen[i] && region[i] == 0 {
            var land = [i], reached = 0
            region[i] = lands.count
            while reached < land.count {
                let cell = land[reached]
                for (bit, step) in steps.enumerated() where ways[cell] & 1 << bit != 0 && region[cell + step.offset] == 0 {
                    region[cell + step.offset] = lands.count
                    land.append(cell + step.offset)
                }
                reached += 1
            }
            lands.append(land)
        }
    }

    /// 猫が立てる高さ。床が空いているか、ベッドやソファの上なら立てる
    func ground(at p: SIMD2<Float>) -> Float? {
        for bed in beds {
            // 縁からは落ちるので、内側だけ
            if simd_reduce_max(bed.away(p)) < -0.14, let height = bed.top?(p) { return height }
        }
        return isInside(p) && isOpen[index(p)] ? floor : nil
    }

    /// `height` の面の上で、間を遮る物がないか。獲物のすぐそばの物は数えない
    func sees(_ goal: SIMD2<Float>, from p: SIMD2<Float>, on height: Float) -> Bool {
        let way = goal - p, count = Int(max(simd_length(way) - 0.12, 0) / 0.05), isLow = height < floor + 0.05
        return (0...count).allSatisfy { i in
            let q = p + way * min(Float(i) * 0.05 / max(simd_length(way), 0.05), 1)
            if fences.contains(where: { $0.contains(q.x, q.y) }) { return false }
            return !isLow || !blocks.contains { simd_reduce_max($0.away(q)) < 0 }
        }
    }

    /// `p` にいちばん近い、立てる所
    func footing(near p: SIMD2<Float>, within reach: Float) -> SIMD3<Float>? {
        if let y = ground(at: p) { return [p.x, y, p.y] }
        return nearest(to: p, within: reach).map { [center($0).x, floor, center($0).y] }
    }

    /// 走り回るときに通る、離れた所をいくつか
    func rounds(from p: SIMD2<Float>, _ count: Int) -> [SIMD3<Float>] {
        var spots: [SIMD3<Float>] = [], here = p
        let reached = field(around: p).map(center)
        for _ in 0..<count {
            guard let next = reached.filter({ simd_distance($0, here) > 1.1 }).randomElement() else { break }
            spots.append([next.x, floor, next.y])
            here = next
        }
        return spots
    }

    /// 走り回れる所。家具に囲まれた狭い所にいるなら、ベッドやソファを越えた先の、広いほう
    private func field(around p: SIMD2<Float>) -> [Int] {
        let near = lands[land(at: p) ?? 0], wide = lands.max { $0.count < $1.count } ?? []
        guard near.count < wide.count / 3, let first = wide.first else { return near }
        let canCross = tops(near: [p.x, floor, p.y]).contains { landing(near: [$0.x, $0.z], toward: p, in: region[first]) != nil }
        return canCross ? wide : near
    }

    /// そこから歩き出せる、つながった床の番号
    private func land(at p: SIMD2<Float>) -> Int? { opening(near: p).map { region[$0] } }

    /// `p` か、すぐそばの、立てる升目
    private func opening(near p: SIMD2<Float>) -> Int? {
        isOpen[index(p)] ? index(p) : nearest(to: p, within: 0.5)
    }

    /// `p` にいちばん近い、立てる升目。`land` を渡すと、そのつながった床の中だけで探す
    private func nearest(to p: SIMD2<Float>, within reach: Float, in land: Int? = nil) -> Int? {
        var best: Int?, least = reach
        for i in cells(around: p, within: [reach, reach]) where isOpen[i] && (land == nil || region[i] == land) {
            let far = simd_distance(center(i), p)
            if far < least { (best, least) = (i, far) }
        }
        return best
    }

    /// `p` から縦横それぞれ `reach` までの升目
    private func cells(around p: SIMD2<Float>, within reach: SIMD2<Float>) -> [Int] {
        let low = (p - reach - origin) / Self.cell, high = (p + reach - origin) / Self.cell
        let across = stride(from: max(Int(low.x.rounded(.up)), 0), through: min(Int(high.x), columns - 1), by: 1)
        return stride(from: max(Int(low.y.rounded(.up)), 0), through: min(Int(high.y), rows - 1), by: 1).flatMap { y in across.map { y * columns + $0 } }
    }

    private func isInside(_ p: SIMD2<Float>) -> Bool {
        let q = (p - origin) / Self.cell
        return q.x > -0.5 && q.y > -0.5 && q.x < Float(columns) - 0.5 && q.y < Float(rows) - 0.5
    }

    private func center(_ i: Int) -> SIMD2<Float> { origin + SIMD2(Float(i % columns), Float(i / columns)) * Self.cell }

    private func index(_ p: SIMD2<Float>) -> Int {
        let q = (p - origin) / Self.cell
        return min(max(Int(q.y.rounded()), 0), rows - 1) * columns + min(max(Int(q.x.rounded()), 0), columns - 1)
    }

    /// 家具のそばの、降りたり跳び乗ったりする床
    private func landing(near p: SIMD2<Float>, toward goal: SIMD2<Float>, in land: Int?) -> SIMD2<Float>? {
        var best: Int?, least = Float.infinity
        for i in isOpen.indices where isOpen[i] && (land == nil || region[i] == land) {
            let q = center(i), away = simd_distance(q, p)
            // 近すぎると真上へ跳ぶことになり、家具のすぐそばでは、下りたときに尻尾が刺さる
            let steep: Float = max(0, 0.45 - away) * 3
            let score: Float = away + 0.25 * simd_distance(q, goal) + steep + tight[i]
            if score < least { (best, least) = (i, score) }
        }
        guard let best, simd_distance(center(best), p) < 1.6 else { return nil }
        return center(best)
    }

    /// `first` から `last` まで、升目を1つずつたどる道。家具のすぐそばより、少し離れた所を通りたがる
    private func cells(from first: Int, to last: Int) -> [Int] {
        var cost = [Float](repeating: .infinity, count: isOpen.count), before = [Int](repeating: first, count: isOpen.count)
        cost[first] = 0
        // 1歩の距離は 1 以上なので、距離を 1 ずつの輪に分けて広げれば、同じ輪の中では順番を問わない
        var rings = [[first]], ring = 0
        while ring < rings.count, Float(ring) <= cost[last] {
            for cell in rings[ring] where Int(cost[cell]) == ring {
                for (bit, step) in steps.enumerated() where ways[cell] & 1 << bit != 0 {
                    let next = cell + step.offset, total = cost[cell] + step.length * (ways[next] == .max ? 1 : 1.5)
                    guard total < cost[next] else { continue }
                    (cost[next], before[next]) = (total, cell)
                    while rings.count <= Int(total) { rings.append([]) }
                    rings[Int(total)].append(next)
                }
            }
            ring += 1
        }
        var path = [last]
        while let cell = path.last, cell != first { path.append(before[cell]) }
        return path.reversed()
    }

    /// `start` は、いま立っている所。升目の真ん中へ戻ってから歩き出さないように渡す
    private func path(from first: Int, to goal: SIMD2<Float>, start: SIMD2<Float>?) -> [SIMD2<Float>]? {
        // つながっていない床へは、探し始める前にあきらめる
        guard let last = nearest(to: goal, within: 0.35, in: region[first]) else { return nil }
        var points = cells(from: first, to: last).map(center)
        if let start, points.count > 1, isOpen[index(start)] { points[0] = start }
        points[points.count - 1] = goal
        // 見通せる所はまっすぐつなぎ、角は丸める。丸めると物にかかる角は、そのまま残す
        var straight = [points[0]], i = 0
        while i < points.count - 1 {
            var next = points.count - 1
            while next > i + 1, !isClear(points[i], points[next]) { next -= 1 }
            straight.append(points[next])
            i = next
        }
        for _ in 0..<2 where straight.count > 2 {
            var round = [straight[0]]
            for i in 1..<straight.count - 1 {
                let before = simd_mix(straight[i], straight[i - 1], [0.25, 0.25]), after = simd_mix(straight[i], straight[i + 1], [0.25, 0.25])
                round += isClear(before, after) ? [before, after] : [straight[i]]
            }
            straight = round + [goal]
        }
        return straight
    }

    private func isClear(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool {
        let count = max(1, Int(simd_distance(a, b) / (Self.cell * 0.5)))
        return (0...count).allSatisfy { isOpen[index(a + (b - a) * Float($0) / Float(count))] }
    }
}
