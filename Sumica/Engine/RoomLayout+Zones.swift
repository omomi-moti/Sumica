import Foundation
import simd

/// 区画の並べ方。動かす・伸ばす・部屋の広さを変えるときに、ほかの区画をどうよけるかを決める。
/// どの操作でも、区画は重ならず、部屋からはみ出さず、`minimumZone` より小さくならない。
///
/// ここで返す間取りは区画と広さだけが新しい。家具は最後に `refitted(to:)` でまとめて運ぶ
extension RoomLayout {
    private static let slack: Float = 0.01

    // MARK: - 動かす

    /// 区画をつかんで動かす。ほかの区画の上なら入れ替え、空いた床ならそこに入る形にする。
    /// いつも動かす前の間取りから計算するので、指を戻せば元どおりになる
    func moving(_ kind: AreaKind, by delta: SIMD2<Float>, finger: SIMD2<Float>) -> (layout: RoomLayout, partner: AreaKind?) {
        guard let zone = zone(kind) else { return (self, nil) }
        let wanted = moved(zone, toX: zone.x + delta.x, z: zone.z + delta.y)
        if canPlace(wanted) { return (placing([wanted]), nil) }
        let finger = simd_clamp(finger, [0.01, 0.01], [width - 0.01, depth - 0.01])
        if let other = zones.first(where: { $0.kind != kind && $0.contains(finger.x, finger.y) }) {
            return (swapping(kind, other.kind), other.kind)
        }
        return (fitted(zone, near: wanted, finger: finger).map { placing([$0]) } ?? self, nil)
    }

    /// 2つの区画の場所を入れ替える。できるだけ、それぞれの大きさを保つ
    func swapping(_ first: AreaKind, _ second: AreaKind) -> RoomLayout {
        guard let a = zone(first), let b = zone(second) else { return self }
        if let layout = reordered(a, b, isVertical: true) ?? reordered(a, b, isVertical: false) { return layout }

        // 互いの場所の四隅に、元の大きさのまま置いてみる。ずれがいちばん小さい置き方を選ぶ
        var best: (layout: RoomLayout, shift: Float)?
        for movedA in Self.aligned(a, in: b) {
            for movedB in Self.aligned(b, in: a) {
                let shift = simd_distance(movedA.center, b.center) + simd_distance(movedB.center, a.center)
                guard shift < best?.shift ?? .infinity else { continue }
                let layout = placing([movedA, movedB])
                if layout.isValid { best = (layout, shift) }
            }
        }
        if let best { return best.layout }

        // どうしても入らなければ、大きさごと交換する
        return placing([Zone(kind: a.kind, sharing: b), Zone(kind: b.kind, sharing: a)])
    }

    /// 同じ列（行）に並んでいるなら、順番だけを入れ替える。間に挟まれた区画は、大きさの差だけずれる
    private func reordered(_ a: Zone, _ b: Zone, isVertical: Bool) -> RoomLayout? {
        func low(_ z: Zone) -> Float { isVertical ? z.z : z.x }
        func length(_ z: Zone) -> Float { isVertical ? z.depth : z.width }
        func isAligned(_ z: Zone) -> Bool {
            isVertical ? abs(z.x - a.x) < 0.05 && abs(z.width - a.width) < 0.05 : abs(z.z - a.z) < 0.05 && abs(z.depth - a.depth) < 0.05
        }
        guard isAligned(b) else { return nil }
        let line = zones.filter { isAligned($0) && low($0) >= min(low(a), low(b)) && low($0) <= max(low(a), low(b)) }.sorted { low($0) < low($1) }
        let gaps = zip(line, line.dropFirst()).map { low($1) - low($0) - length($0) } + [0]
        var cursor = low(line[0])
        let next = zip(line, gaps).map { place, gap in
            var zone = place.kind == a.kind ? b : place.kind == b.kind ? a : place
            if isVertical { zone.z = cursor } else { zone.x = cursor }
            cursor += length(zone) + gap
            return zone
        }
        let layout = placing(next)
        return layout.isValid ? layout : nil
    }

    private static func aligned(_ zone: Zone, in place: Zone) -> [Zone] {
        [place.x, place.maxX - zone.width].flatMap { x in
            [place.z, place.maxZ - zone.depth].map { Zone(kind: zone.kind, x: x, z: $0, width: zone.width, depth: zone.depth) }
        }
    }

    /// 指の下の空きに入る、いちばん大きい形。元の大きさは超えない。
    /// 向きを変えるとずっと広く取れるときは、縦横を入れ替える
    private func fitted(_ zone: Zone, near wanted: Zone, finger: SIMD2<Float>) -> Zone? {
        let others = zones.filter { $0.kind != zone.kind }, edges = edges(besides: zone.kind)
        var best: (zone: Zone, area: Float, distance: Float)?
        for x0 in Set(edges.x) where x0 <= finger.x {
            for x1 in Set(edges.x) where x1 > finger.x && x1 - x0 >= Self.minimumZone {
                for z0 in Set(edges.z) where z0 <= finger.y {
                    for z1 in Set(edges.z) where z1 > finger.y && z1 - z0 >= Self.minimumZone {
                        let free = Zone(kind: zone.kind, x: x0, z: z0, width: x1 - x0, depth: z1 - z0)
                        guard !others.contains(where: free.overlaps) else { continue }
                        for isTurned in [false, true] {
                            let width = min(isTurned ? zone.depth : zone.width, free.width)
                            let depth = min(isTurned ? zone.width : zone.depth, free.depth)
                            let center = isTurned ? finger : wanted.center
                            let x = min(max(Self.snap(center.x - width / 2), free.x), free.maxX - width)
                            let z = min(max(Self.snap(center.y - depth / 2), free.z), free.maxZ - depth)
                            let next = Zone(kind: zone.kind, x: x, z: z, width: width, depth: depth)
                            let area = width * depth * (isTurned ? 0.7 : 1), distance = simd_distance(next.center, center)
                            if let best, area < best.area - 0.001 || (area < best.area + 0.001 && distance >= best.distance) { continue }
                            best = (next, area, distance)
                        }
                    }
                }
            }
        }
        return best?.zone
    }

    // MARK: - 伸ばす

    /// 1つの角を動かす。先にある区画は押されてずれ、行き場がなくなると奥のものから縮む
    func stretching(_ kind: AreaKind, isRight: Bool, isBottom: Bool, by delta: SIMD2<Float>) -> RoomLayout {
        guard let zone = zone(kind) else { return self }
        let target = stretched(zone, isRight: isRight, isBottom: isBottom, by: delta)
        var next = self
        next.moveEdge(of: kind, isVertical: false, isForward: isRight, to: isRight ? target.maxX : target.x)
        next.moveEdge(of: kind, isVertical: true, isForward: isBottom, to: isBottom ? target.maxZ : target.z)
        return next
    }

    private mutating func moveEdge(of kind: AreaKind, isVertical: Bool, isForward: Bool, to edge: Float) {
        guard let index = zones.firstIndex(where: { $0.kind == kind }) else { return }
        var span = Span(zones[index], isVertical, isForward)
        let wanted = isForward ? edge : -edge
        // 外へ広げるときだけ、先にある区画を押す
        span.high = wanted <= span.high ? wanted : shove(to: wanted, from: span, besides: kind, isVertical, isForward)
        zones[index] = span.applied(to: zones[index], isVertical, isForward)
    }

    // MARK: - 部屋の広さ

    /// 広さを変える。狭めると、壁が区画を内側へ押す。これ以上縮められないところで止まる
    func resized(width newWidth: Float, depth newDepth: Float) -> RoomLayout {
        var next = self
        next.moveWall(isVertical: false, to: min(max(newWidth, Self.widthRange.lowerBound), Self.widthRange.upperBound))
        next.moveWall(isVertical: true, to: min(max(newDepth, Self.depthRange.lowerBound), Self.depthRange.upperBound))
        return next
    }

    private mutating func moveWall(isVertical: Bool, to size: Float) {
        let old = isVertical ? depth : width
        guard size != old else { return }
        if size < old {
            let everything = Span(low: -.infinity, high: -.infinity, from: -.infinity, to: .infinity)
            let edge = -shove(to: -size, from: everything, besides: nil, isVertical, false)
            if isVertical { depth = edge } else { width = edge }
            return
        }
        // 広げたときは、壁に付いていた区画がついていく。両側の壁に付いていれば伸びる
        for i in zones.indices {
            var span = Span(zones[i], isVertical, true)
            guard abs(span.high - old) < 0.05 else { continue }
            if span.low > 0.05 { span.low += size - span.high }
            span.high = size
            zones[i] = span.applied(to: zones[i], isVertical, true)
        }
        if isVertical { depth = size } else { width = size }
    }

    // MARK: - 押しのける

    /// 押す向きを正とした、区画の範囲。上下左右の4通りを同じ計算で扱うために使う
    private struct Span {
        var low: Float, high: Float
        /// 押す向きと直交する範囲
        let from: Float, to: Float

        init(low: Float, high: Float, from: Float, to: Float) { (self.low, self.high, self.from, self.to) = (low, high, from, to) }

        init(_ zone: Zone, _ isVertical: Bool, _ isForward: Bool) {
            let along = isVertical ? (zone.z, zone.maxZ) : (zone.x, zone.maxX)
            let across = isVertical ? (zone.x, zone.maxX) : (zone.z, zone.maxZ)
            self.init(low: isForward ? along.0 : -along.1, high: isForward ? along.1 : -along.0, from: across.0, to: across.1)
        }

        func meets(_ other: Span) -> Bool { from < other.to - slack && to > other.from + slack }

        func applied(to zone: Zone, _ isVertical: Bool, _ isForward: Bool) -> Zone {
            var zone = zone
            let start = isForward ? low : -high
            if isVertical { (zone.z, zone.depth) = (start, high - low) } else { (zone.x, zone.width) = (start, high - low) }
            return zone
        }
    }

    /// `pusher` の先端を `wanted` まで進め、当たる区画を順に押す。実際に進めたところを返す
    private mutating func shove(to wanted: Float, from pusher: Span, besides kind: AreaKind?, _ isVertical: Bool, _ isForward: Bool) -> Float {
        let end: Float = isForward ? (isVertical ? depth : width) : 0
        let ahead = zones.indices
            .filter { zones[$0].kind != kind }
            .map { (index: $0, span: Span(zones[$0], isVertical, isForward)) }
            .filter { $0.span.low >= pusher.high - Self.slack }
            .sorted { $0.span.low < $1.span.low }
        var spans = ahead.map(\.span)

        // 奥から順に、最小まで縮めたときにどこまで下がれるかを求める
        var latest = [Float](repeating: end - Self.minimumZone, count: spans.count)
        for i in spans.indices.reversed() {
            for k in spans.indices where k > i && spans[i].meets(spans[k]) { latest[i] = min(latest[i], latest[k] - Self.minimumZone) }
        }
        let limit = spans.indices.filter { pusher.meets(spans[$0]) }.map { latest[$0] }.min() ?? end
        let edge = min(wanted, limit)

        for i in spans.indices {
            let length = spans[i].high - spans[i].low
            var low = spans[i].low, high = end
            if pusher.meets(spans[i]) { low = max(low, edge) }
            for k in spans.indices where k != i && spans[i].meets(spans[k]) {
                if k < i { low = max(low, spans[k].high) } else { high = min(high, latest[k]) }
            }
            high = min(low + length, high)
            // 1cm ほどの誤差が積もっても、最小の大きさは割らない
            spans[i].low = min(low, high - Self.minimumZone)
            spans[i].high = high
        }
        for (entry, span) in zip(ahead, spans) { zones[entry.index] = span.applied(to: zones[entry.index], isVertical, isForward) }
        return edge
    }

    // MARK: - 足す

    /// 区画を足す。空きがなければ、いちばん広い区画を半分に分ける。どれも分けられなければ false
    mutating func addZone(_ kind: AreaKind) -> Bool {
        guard zone(kind) == nil else { return true }
        for size in [Float(1.6), 1.2, 0.9, Self.minimumZone] {
            for z in stride(from: Float(0), through: depth - size + 0.001, by: Self.grid) {
                for x in stride(from: Float(0), through: width - size + 0.001, by: Self.grid) {
                    let candidate = Zone(kind: kind, x: x, z: z, width: size, depth: size)
                    guard canPlace(candidate) else { continue }
                    zones.append(candidate)
                    return true
                }
            }
        }
        let halves = zones.indices.filter { max(zones[$0].width, zones[$0].depth) >= Self.minimumZone * 2 }
        guard let index = halves.max(by: { zones[$0].width * zones[$0].depth < zones[$1].width * zones[$1].depth }) else { return false }
        let isWide = zones[index].width >= zones[index].depth
        if isWide { zones[index].width /= 2 } else { zones[index].depth /= 2 }
        var added = Zone(kind: kind, sharing: zones[index])
        if isWide { added.x = added.maxX } else { added.z = added.maxZ }
        zones.append(added)
        return true
    }

    // MARK: - 位置の決め方

    /// 近くにある辺へ寄せる。なければ 10cm の目盛りに乗せる
    private func snapped(_ value: Float, to edges: [Float]) -> Float {
        guard let edge = edges.min(by: { abs($0 - value) < abs($1 - value) }), abs(edge - value) < 0.08 else { return Self.snap(value) }
        return edge
    }

    private func edges(besides kind: AreaKind) -> (x: [Float], z: [Float]) {
        let others = zones.filter { $0.kind != kind }
        return ([0, width] + others.flatMap { [$0.x, $0.maxX] }, [0, depth] + others.flatMap { [$0.z, $0.maxZ] })
    }

    private func moved(_ zone: Zone, toX x: Float, z: Float) -> Zone {
        let edges = edges(besides: zone.kind)
        var zone = zone
        // 左右（上下）どちらの辺でも、隣の辺にそろう
        zone.x = min(max(snapped(x, to: edges.x + edges.x.map { $0 - zone.width }), 0), width - zone.width)
        zone.z = min(max(snapped(z, to: edges.z + edges.z.map { $0 - zone.depth }), 0), depth - zone.depth)
        return zone
    }

    /// 1つの角を動かす。向かいの角は動かない
    private func stretched(_ zone: Zone, isRight: Bool, isBottom: Bool, by delta: SIMD2<Float>) -> Zone {
        let edges = edges(besides: zone.kind)
        func stretch(_ low: Float, _ high: Float, _ movesHigh: Bool, _ delta: Float, _ edges: [Float], _ limit: Float) -> (Float, Float) {
            if movesHigh { return (low, min(max(snapped(high + delta, to: edges), low + Self.minimumZone), limit)) }
            return (max(min(snapped(low + delta, to: edges), high - Self.minimumZone), 0), high)
        }
        let x = stretch(zone.x, zone.maxX, isRight, delta.x, edges.x, width)
        let z = stretch(zone.z, zone.maxZ, isBottom, delta.y, edges.z, depth)
        return Zone(kind: zone.kind, x: x.0, z: z.0, width: x.1 - x.0, depth: z.1 - z.0)
    }

    private func canPlace(_ zone: Zone) -> Bool {
        zone.width >= Self.minimumZone - 0.001 && zone.depth >= Self.minimumZone - 0.001
            && zone.x >= -0.001 && zone.z >= -0.001 && zone.maxX <= width + 0.001 && zone.maxZ <= depth + 0.001
            && !zones.contains { $0.kind != zone.kind && $0.overlaps(zone) }
    }

    var isValid: Bool { zones.allSatisfy(canPlace) }

    private func placing(_ changed: [Zone]) -> RoomLayout {
        var next = self
        for zone in changed { if let index = next.zones.firstIndex(where: { $0.kind == zone.kind }) { next.zones[index] = zone } }
        return next
    }
}

// MARK: - 家具を運ぶ

extension RoomLayout {
    /// 区画と広さを `shape` に合わせ、家具を一緒に運ぶ
    func refitted(to shape: RoomLayout) -> RoomLayout {
        var next = shape
        next.items = items
        let owners = items.map { zone(at: $0.x, $0.z)?.kind }
        func hasMoved(_ kind: AreaKind) -> Bool { zone(kind) != shape.zone(kind) && shape.zone(kind) != nil }

        for i in items.indices where !(owners[i].map(hasMoved) ?? false) {
            // 壁付けの家具は、動いた壁についていく
            let half = items[i].halfExtents
            if items[i].x + half.x > width - 0.06 { next.items[i].x += next.width - width }
            if items[i].z + half.y > depth - 0.06 { next.items[i].z += next.depth - depth }
            next.items[i] = next.settled(next.items[i], wallSnap: 0.02)
        }
        for old in zones where hasMoved(old.kind) {
            guard let new = shape.zone(old.kind) else { continue }
            next.carry(items.indices.filter { owners[$0] == old.kind }, from: old, to: new, avoiding: items.indices.filter { owners[$0] == nil })
        }
        next.untangle(since: self, owners: owners)
        return next
    }

    /// 運んだ結果、新しくぶつかった家具をほどく。椅子を机に入れるなど、もともとの重なりはそのまま残す
    private mutating func untangle(since old: RoomLayout, owners: [AreaKind?]) {
        func overlap(_ a: Item, _ b: Item) -> Float {
            let reach = a.halfExtents + b.halfExtents
            return max(0, min(reach.x - abs(a.x - b.x), reach.y - abs(a.z - b.z)))
        }
        let solid = items.indices.filter { !items[$0].kind.isFlat }
        /// もとの重なりより深くぶつかっている量の合計。水回りの仕切りに食い込んだ分も数える
        func trouble(_ item: Item, _ i: Int) -> Float {
            var sum: Float = 0
            for k in solid where k != i { sum += max(0, overlap(item, items[k]) - max(0.02, overlap(old.items[i], old.items[k]) + 0.01)) }
            let half = item.halfExtents
            for zone in zones where zone.kind.isWet && zone.kind != owners[i] {
                let depth = min(half.x + zone.width / 2 - abs(item.x - zone.center.x), half.y + zone.depth / 2 - abs(item.z - zone.center.y))
                sum += max(0, depth - 0.03)
            }
            return sum
        }
        func size(_ i: Int) -> Float { items[i].halfExtents.x * items[i].halfExtents.y }

        // 小さい物ほど動かしやすいので、小さい順に避けさせる
        for i in solid.sorted(by: { size($0) < size($1) }) {
            let now = trouble(items[i], i)
            guard now > 0 else { continue }
            let half = items[i].halfExtents
            var best: (item: Item, cost: Float)?
            for z in stride(from: half.y, through: max(half.y, depth - half.y), by: 0.08) {
                for x in stride(from: half.x, through: max(half.x, width - half.x), by: 0.08) {
                    // 元の区画の中を優先し、なければ近くの空きへ出す
                    let isHome = owners[i].flatMap { zone($0) }?.contains(x, z) ?? true
                    let cost = simd_distance(SIMD2<Float>(x, z), SIMD2<Float>(items[i].x, items[i].z)) + (isHome ? 0 : 1.5)
                    guard cost < best?.cost ?? .infinity else { continue }
                    var item = items[i]
                    (item.x, item.z) = (x, z)
                    item = settled(item, wallSnap: 0)
                    if trouble(item, i) == 0 { best = (item, cost) }
                }
            }
            if let best { items[i] = best.item }
        }
    }

    /// 机と椅子のように重なっている家具は、ひとまとまりで運ぶ。
    /// 壁ぎわの物は壁ぎわに、真ん中の物は真ん中に置く
    private mutating func carry(_ members: [Int], from old: Zone, to new: Zone, avoiding outside: [Int]) {
        let isSameSize = abs(old.width - new.width) < 0.005 && abs(old.depth - new.depth) < 0.005
        if isSameSize {
            for i in members {
                items[i].x += new.x - old.x
                items[i].z += new.z - old.z
                items[i] = settled(items[i], wallSnap: 0)
            }
            return
        }
        // 敷物も含めたまとまりが入るならそのまま、入らなければ敷物だけ別に運ぶ
        var groups: [[Int]] = []
        for group in clusters(of: members) {
            if fits(group, in: new) { groups.append(group) } else {
                groups += clusters(of: group.filter { !items[$0].kind.isFlat }) + group.filter { items[$0].kind.isFlat }.map { [$0] }
            }
        }
        var taken = outside.filter { !items[$0].kind.isFlat }
        for group in groups.sorted(by: { area(of: $0) > area(of: $1) }) {
            place(group, from: old, to: new, avoiding: taken)
            taken += group.filter { !items[$0].kind.isFlat }
        }
    }

    private func box(of group: [Int]) -> (low: SIMD2<Float>, high: SIMD2<Float>) {
        group.reduce((SIMD2(repeating: .infinity), SIMD2(repeating: -.infinity))) { box, i in
            let p = SIMD2(items[i].x, items[i].z), half = items[i].halfExtents
            return (simd_min(box.0, p - half), simd_max(box.1, p + half))
        }
    }

    private func area(of group: [Int]) -> Float {
        let box = box(of: group), size = box.high - box.low
        return size.x * size.y
    }

    private func fits(_ group: [Int], in zone: Zone) -> Bool {
        let box = box(of: group), size = box.high - box.low
        return (size.x <= zone.width && size.y <= zone.depth) || (size.y <= zone.width && size.x <= zone.depth)
    }

    private func clusters(of members: [Int]) -> [[Int]] {
        var groups: [[Int]] = []
        for i in members {
            let touching = groups.indices.filter { groups[$0].contains { isColliding(items[$0], items[i]) } }
            let merged = touching.flatMap { groups[$0] } + [i]
            for g in touching.reversed() { groups.remove(at: g) }
            groups.append(merged)
        }
        return groups
    }

    private func isColliding(_ a: Item, _ b: Item) -> Bool {
        let reach = a.halfExtents + b.halfExtents
        return abs(a.x - b.x) < reach.x - 0.02 && abs(a.z - b.z) < reach.y - 0.02
    }

    private mutating func place(_ group: [Int], from old: Zone, to new: Zone, avoiding taken: [Int]) {
        let box = box(of: group), size = box.high - box.low, center = (box.low + box.high) / 2
        /// 余白のどこにいたか。0 なら左（奥）の端、1 なら右（手前）の端
        func share(_ before: Float, _ after: Float) -> Float {
            let before = max(before, 0), after = max(after, 0)
            return before + after < 0.01 ? 0.5 : before / (before + after)
        }
        let u = share(box.low.x - old.x, old.maxX - box.high.x), v = share(box.low.y - old.z, old.maxZ - box.high.y)
        let isTurned = !(size.x <= new.width && size.y <= new.depth) && size.y <= new.width && size.x <= new.depth
        let solid = group.filter { !items[$0].kind.isFlat }

        func arranged(at target: SIMD2<Float>, isTurned: Bool) -> [Item] {
            group.map { i in
                var item = items[i]
                var offset = SIMD2(item.x, item.z) - center
                if isTurned {
                    offset = [offset.y, -offset.x]
                    item.turn += .pi / 2
                }
                item.x = target.x + offset.x
                item.z = target.y + offset.y
                return settled(item, wallSnap: 0)
            }
        }
        func isFree(_ moved: [Item]) -> Bool {
            solid.isEmpty || !moved.contains { item in !item.kind.isFlat && taken.contains { isColliding(items[$0], item) } }
        }

        let extent = isTurned ? SIMD2(size.y, size.x) : size
        // 左回りに 90° 回すと、奥にあった物は左へ、左にあった物は手前へ来る
        let at = isTurned ? SIMD2(v, 1 - u) : SIMD2(u, v)
        let room = simd_max(SIMD2(new.width, new.depth) - extent, .zero)
        var target = SIMD2(new.x, new.z) + extent / 2 + room * at
        if extent.x > new.width { target.x = new.center.x }
        if extent.y > new.depth { target.y = new.center.y }
        var chosen = arranged(at: target, isTurned: isTurned)

        if !isFree(chosen) {
            // ほかの家具とぶつかるなら、区画の中でいちばん近い空きへずらす
            var best: (items: [Item], distance: Float)?
            for turned in [isTurned, !isTurned] where best == nil {
                let extent = turned ? SIMD2(size.y, size.x) : size
                guard extent.x <= new.width, extent.y <= new.depth else { continue }
                for z in stride(from: new.z + extent.y / 2, through: new.maxZ - extent.y / 2 + 0.001, by: 0.05) {
                    for x in stride(from: new.x + extent.x / 2, through: new.maxX - extent.x / 2 + 0.001, by: 0.05) {
                        let distance = simd_distance([x, z], target)
                        guard distance < best?.distance ?? .infinity else { continue }
                        let moved = arranged(at: [x, z], isTurned: turned)
                        if isFree(moved) { best = (moved, distance) }
                    }
                }
            }
            if let best { chosen = best.items }
        }
        for (i, item) in zip(group, chosen) { items[i] = item }
    }
}

extension RoomLayout.Zone {
    /// 別の区画と同じ場所・同じ大きさ
    init(kind: AreaKind, sharing place: RoomLayout.Zone) {
        self = place
        self.kind = kind
    }

    var center: SIMD2<Float> { [x + width / 2, z + depth / 2] }
}
