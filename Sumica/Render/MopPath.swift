import Foundation
import simd

/// 掃除道具が進む1歩
struct MopStep {
    var position: SIMD3<Float>
    /// 進む向き。頭はこれと直角に構える
    var heading: Float
    /// ここで拭き取る床の位置。よけて通った家具の分は、そばを通るときに一緒に拭く
    var wipes: [SIMD2<Float>]
}

/// `MopRoute` の往復に、部屋の家具を合わせる。
/// 低い家具は手前から持ち上げて越え、高い家具は床をまわり込む。床が残っていなければ、いちばん低い所を越える
struct MopPath {
    /// 頭の幅と奥行き。拭いた跡の幅と同じにそろえる。どの道具も、動きを含めてこの大きさに収める
    static let head = SIMD2<Float>(0.46, 0.19)
    /// これより高い所へは登らない
    private static let climbLimit: Float = 0.9
    /// 進む距離に対する、上げ下げの急さ
    private static let slope: Float = 2.4
    private static let cell: Float = 0.05
    private static let step: Float = 0.04

    private let rect: FloorRect
    private let origin: SIMD2<Float>
    private let columns: Int, rows: Int
    /// そこを通るのに要る高さ。よけて通れる場所では、登れる家具だけを数える
    private var clearance: [Float] = []
    /// 高い家具に触れずに通れる
    private var isOpen: [Bool] = []

    static func steps(in area: ZoneModel, of model: RoomModel, brushRadius: Float) -> [MopStep] {
        let route = MopRoute.points(width: area.rect.width, depth: area.rect.depth, brushRadius: brushRadius)
        let line = route.map { uv in
            let p = area.rect.point(uv.x, uv.y)
            return SIMD2(p.x, p.z)
        }
        return MopPath(area, model).follow(line)
    }

    private init(_ area: ZoneModel, _ model: RoomModel) {
        rect = area.rect
        let margin: Float = 0.3
        origin = [rect.minX - margin, rect.minZ - margin]
        columns = Int((rect.width + margin * 2) / Self.cell) + 1
        rows = Int((rect.depth + margin * 2) / Self.cell) + 1

        let near = model.furniture.filter { piece in
            let reach = simd_length(piece.kind.footprint) / 2
            return piece.home.x + reach > origin.x && piece.home.x - reach < rect.maxX + margin
                && piece.home.z + reach > origin.y && piece.home.z - reach < rect.maxZ + margin
        }
        var tops = [Float](repeating: 0, count: columns * rows)
        for i in tops.indices {
            let p = center(i)
            // 画面のような薄い板が升目の間からこぼれないよう、1つの升を4点で見る
            for dx in [-Self.cell / 4, Self.cell / 4] {
                for dz in [-Self.cell / 4, Self.cell / 4] {
                    for piece in near { tops[i] = max(tops[i], piece.obstacleHeight(p.x + dx, p.y + dz) ?? 0) }
                }
            }
        }
        // 頭は進む向きで回るので、どの向きでも収まる円で見る。升目の粗さの分だけ余裕を足す
        let reach = simd_length(Self.head) / 2 + Self.cell * 0.7
        clearance = Self.spread(tops, by: reach, columns, rows)
        isOpen = clearance.map { $0 <= Self.climbLimit }
    }

    private func center(_ i: Int) -> SIMD2<Float> { origin + SIMD2(Float(i % columns), Float(i / columns)) * Self.cell }

    private func index(_ p: SIMD2<Float>) -> Int {
        let q = (p - origin) / Self.cell
        return min(max(Int(q.y.rounded()), 0), rows - 1) * columns + min(max(Int(q.x.rounded()), 0), columns - 1)
    }

    /// 頭を壁と平行にしたときに、区画に収まる位置
    private func isInside(_ p: SIMD2<Float>) -> Bool {
        let edge = Self.head.y / 2
        return p.x > rect.minX + edge && p.x < rect.maxX - edge && p.y > rect.minZ + edge && p.y < rect.maxZ - edge
    }

    /// 頭の向きに合わせて、区画からはみ出さない所まで寄せる
    private func inside(_ p: SIMD2<Float>, heading: Float) -> SIMD2<Float> {
        let c = abs(cos(heading)), s = abs(sin(heading)), half = Self.head / 2
        let x = min(half.x * c + half.y * s, rect.width / 2), z = min(half.x * s + half.y * c, rect.depth / 2)
        return [min(max(p.x, rect.minX + x), rect.maxX - x), min(max(p.y, rect.minZ + z), rect.maxZ - z)]
    }

    private static func spread(_ source: [Float], by radius: Float, _ columns: Int, _ rows: Int) -> [Float] {
        let reach = Int((radius / cell).rounded(.up))
        let disc = (-reach...reach).flatMap { y in (-reach...reach).map { SIMD2($0, y) } }
            .filter { simd_length(SIMD2(Float($0.x), Float($0.y))) * cell <= radius }
        var result = source
        for y in 0..<rows {
            for x in 0..<columns {
                var top: Float = 0
                for d in disc where (0..<columns).contains(x + d.x) && (0..<rows).contains(y + d.y) { top = max(top, source[(y + d.y) * columns + x + d.x]) }
                result[y * columns + x] = top
            }
        }
        return result
    }

    // MARK: - 道のり

    private func follow(_ line: [SIMD2<Float>]) -> [MopStep] {
        var path: [(point: SIMD2<Float>, wipes: [SIMD2<Float>])] = []
        var skipped: [SIMD2<Float>] = []
        for point in line {
            guard isOpen[index(point)] else {
                skipped.append(point)
                continue
            }
            if !skipped.isEmpty, let last = path.last?.point {
                let bridge = detour(from: last, to: point)
                var wipes = bridge.map { [$0] }
                for p in skipped {
                    guard let nearest = bridge.indices.min(by: { simd_distance(bridge[$0], p) < simd_distance(bridge[$1], p) }) else { break }
                    wipes[nearest].append(p)
                }
                path += zip(bridge, wipes).map { ($0, $1) }
                if !bridge.isEmpty { skipped = [] }
            }
            path.append((point, skipped + [point]))
            skipped = []
        }
        // 床がまったく残っていない区画では、往復のまま上を越えていく
        guard !path.isEmpty else { return raised(line.map { ($0, [$0]) }) }
        path[path.count - 1].wipes += skipped
        return raised(path)
    }

    /// 次の床までをつなぐ道。遠まわりと、持ち上げる高さとの兼ね合いで選ぶ
    private func detour(from start: SIMD2<Float>, to goal: SIMD2<Float>) -> [SIMD2<Float>] {
        let source = index(start), target = index(goal)
        var cost = [Float](repeating: .infinity, count: columns * rows), previous = [Int](repeating: -1, count: columns * rows)
        var frontier: [(cell: Int, cost: Float)] = [(source, 0)]
        cost[source] = 0
        while let best = frontier.indices.min(by: { frontier[$0].cost < frontier[$1].cost }) {
            let current = frontier.remove(at: best)
            if current.cell == target { break }
            guard current.cost <= cost[current.cell] else { continue }
            let x = current.cell % columns, y = current.cell / columns
            for dy in -1...1 {
                for dx in -1...1 where (dx != 0 || dy != 0) && (0..<columns).contains(x + dx) && (0..<rows).contains(y + dy) {
                    let next = (y + dy) * columns + x + dx
                    guard isInside(center(next)) else { continue }
                    let length = (dx != 0 && dy != 0 ? 1.414 : 1) * (1 + clearance[next] * 3 + (isOpen[next] ? 0 : 4))
                    guard current.cost + length < cost[next] else { continue }
                    cost[next] = current.cost + length
                    previous[next] = current.cell
                    frontier.append((next, cost[next]))
                }
            }
        }
        guard cost[target] < .infinity else { return [] }
        var cells = [target]
        while let last = cells.last, last != source { cells.append(previous[last]) }
        var points = cells.reversed().map(center)
        guard points.count > 1 else { return [] }
        (points[0], points[points.count - 1]) = (start, goal)
        // 角張った道をならす。よけた家具へ戻らない範囲で
        for _ in 0..<12 {
            for i in points.indices.dropFirst().dropLast() {
                let smooth = (points[i - 1] + points[i] * 2 + points[i + 1]) / 4
                if clearance[index(smooth)] <= clearance[index(points[i])] { points[i] = smooth }
            }
        }
        return MopRoute.resampled(points, step: Self.step)
    }

    // MARK: - 高さと向き

    private func raised(_ path: [(point: SIMD2<Float>, wipes: [SIMD2<Float>])]) -> [MopStep] {
        guard !path.isEmpty else { return [] }
        let headings = path.indices.map { i in
            let a = path[max(0, i - 4)].point, b = path[min(path.count - 1, i + 4)].point
            return atan2(b.x - a.x, b.y - a.y)
        }
        let points = path.indices.map { inside(path[$0].point, heading: headings[$0]) }
        // 高い物の手前から上がり、過ぎてから下りる
        let need = points.map { max(clearance[index($0)] + 0.01, RoomModel.dustHeight) }
        var height = need
        func settle() {
            for i in height.indices.dropFirst() { height[i] = max(height[i], height[i - 1] - Self.slope * simd_distance(points[i], points[i - 1])) }
            for i in height.indices.dropLast().reversed() { height[i] = max(height[i], height[i + 1] - Self.slope * simd_distance(points[i], points[i + 1])) }
        }
        settle()
        for _ in 0..<4 {
            let before = height
            for i in height.indices.dropFirst().dropLast() { height[i] = max(need[i], (before[i - 1] + before[i] + before[i + 1]) / 3) }
        }

        return path.indices.map { i in
            MopStep(position: [points[i].x, height[i], points[i].y], heading: headings[i], wipes: path[i].wipes)
        }
    }
}
