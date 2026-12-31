import Foundation
import simd

/// 部屋の間取り。広さ・区画・家具を1つの値で持つ。
/// 値型なので、元に戻す・保存・見本の差し替えがすべて代入だけで済む。
/// 座標はメートルで、部屋の左奥の角を原点にする。
struct RoomLayout: Codable, Equatable {
    struct Zone: Codable, Equatable {
        var kind: AreaKind
        var x: Float, z: Float, width: Float, depth: Float

        var maxX: Float { x + width }
        var maxZ: Float { z + depth }

        func contains(_ px: Float, _ pz: Float) -> Bool { px >= x && px <= maxX && pz >= z && pz <= maxZ }

        func overlaps(_ o: Zone) -> Bool {
            let slack: Float = 0.01
            return x < o.maxX - slack && maxX > o.x + slack && z < o.maxZ - slack && maxZ > o.z + slack
        }

        func point(_ u: Float, _ v: Float) -> SIMD2<Float> { [x + width * u, z + depth * v] }
    }

    struct Item: Codable, Equatable, Identifiable {
        var id = UUID()
        var kind: FurnitureKind
        var x: Float, z: Float
        /// ラジアン。真上から見て反時計回り
        var turn: Float = 0
        /// `Palette.swatches` の番号。nil なら家具ごとの既定色
        var swatch: Int?

        init(_ kind: FurnitureKind, _ position: SIMD2<Float>, turn: Float = 0, swatch: Int? = nil) {
            self.kind = kind
            x = position.x
            z = position.y
            self.turn = turn
            self.swatch = swatch
        }

        /// 項目を足すときは、ここに `?? 既定値` で足す。以前の版の記録にはその項目がない
        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
            kind = try values.decode(FurnitureKind.self, forKey: .kind)
            x = try values.decode(Float.self, forKey: .x)
            z = try values.decode(Float.self, forKey: .z)
            turn = try values.decodeIfPresent(Float.self, forKey: .turn) ?? 0
            swatch = try values.decodeIfPresent(Int.self, forKey: .swatch)
        }
    }

    var width: Float
    var depth: Float
    var zones: [Zone]
    var items: [Item]
    /// この版が知らない家具。描かないが、保存するときに書き戻す
    private(set) var unknownItems: [UnknownItem] = []

    static let widthRange: ClosedRange<Float> = 2.6...6.0
    static let depthRange: ClosedRange<Float> = 2.8...6.6
    /// いちばん広い部屋を平面図で見ても 44pt を下回らない大きさ
    static let minimumZone: Float = 0.77
    static let grid: Float = 0.1

    func zone(_ kind: AreaKind) -> Zone? { zones.first { $0.kind == kind } }
    func zone(at x: Float, _ z: Float) -> Zone? { zones.first { $0.contains(x, z) } }

    // MARK: - 家具

    /// 壁からはみ出さず、壁の近くでは吸い付く位置
    func settled(_ item: Item, wallSnap: Float = 0.12) -> Item {
        var item = item
        let half = item.halfExtents
        func settle(_ value: Float, _ half: Float, _ limit: Float) -> Float {
            guard half * 2 < limit else { return limit / 2 }
            let margin: Float = 0.02
            let low = half + margin, high = limit - half - margin
            if value < low + wallSnap { return low }
            if value > high - wallSnap { return high }
            return value
        }
        item.x = settle(item.x, half.x, width)
        item.z = settle(item.z, half.y, depth)
        return item
    }

    /// ほかの家具にぶつからない、部屋の中心にいちばん近い場所
    func openSpot(for kind: FurnitureKind) -> Item {
        let center = SIMD2(width, depth) / 2
        let fallback = settled(Item(kind, center), wallSnap: 0)
        guard !kind.isFlat else { return fallback }
        let half = fallback.halfExtents
        let others = items.filter { !$0.kind.isFlat }
        // 置き場の決まっている物はその区画へ、それ以外は居室へ。間仕切りをまたがせない
        let wet = zones.filter(\.kind.isWet)
        let home = kind.homeZone.flatMap(zone)
        var best: (item: Item, distance: Float)?
        for z in stride(from: half.y, through: max(half.y, depth - half.y), by: 0.15) {
            for x in stride(from: half.x, through: max(half.x, width - half.x), by: 0.15) {
                let distance = simd_length(SIMD2(x, z) - center)
                guard distance < best?.distance ?? .infinity else { continue }
                let box = (minX: x - half.x, maxX: x + half.x, minZ: z - half.y, maxZ: z + half.y)
                if let home {
                    guard box.minX >= home.x, box.maxX <= home.maxX, box.minZ >= home.z, box.maxZ <= home.maxZ else { continue }
                } else {
                    guard !wet.contains(where: { box.minX < $0.maxX && box.maxX > $0.x && box.minZ < $0.maxZ && box.maxZ > $0.z }) else { continue }
                }
                let isFree = others.allSatisfy { other in
                    let reach = other.halfExtents + half
                    return abs(other.x - x) >= reach.x || abs(other.z - z) >= reach.y
                }
                if isFree { best = (settled(Item(kind, [x, z]), wallSnap: 0), distance) }
            }
        }
        return best?.item ?? fallback
    }

    /// 足した区画に、それらしい家具が1つもなければ置く
    mutating func furnish(_ kind: AreaKind) {
        let main: FurnitureKind? = switch kind {
        case .desk: .desk
        case .floor: nil
        case .bed: .bed
        case .kitchen: .kitchen
        case .bath: .tub
        case .toilet: .toilet
        }
        guard let main, let zone = zone(kind), !items.contains(where: { $0.kind.family == main.family }) else { return }
        items.append(settled(Item(main, zone.point(0.5, 0.5)), wallSnap: 0))
    }

    static func snap(_ value: Float) -> Float { (value / grid).rounded() * grid }
}

// MARK: - 読み書き

/// 新しい版で足した家具や、やめた家具が1つあるだけで、部屋ごと開けなくなるのを防ぐ
extension RoomLayout {
    struct UnknownItem: Codable, Equatable {
        var id: UUID?
        var kind: String
        var x: Float, z: Float
        var turn: Float?
        var swatch: Int?
    }

    private enum SavedItem: Codable {
        case known(Item), unknown(UnknownItem)

        init(from decoder: any Decoder) throws {
            let item = try UnknownItem(from: decoder)
            self = FurnitureKind(rawValue: item.kind) == nil ? .unknown(item) : .known(try Item(from: decoder))
        }

        func encode(to encoder: any Encoder) throws {
            switch self {
            case .known(let item): try item.encode(to: encoder)
            case .unknown(let item): try item.encode(to: encoder)
            }
        }
    }

    private enum CodingKeys: CodingKey { case width, depth, zones, items }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        width = try values.decode(Float.self, forKey: .width)
        depth = try values.decode(Float.self, forKey: .depth)
        zones = try values.decode([Zone].self, forKey: .zones)
        items = []
        for saved in try values.decode([SavedItem].self, forKey: .items) {
            switch saved {
            case .known(let item): items.append(item)
            case .unknown(let item): unknownItems.append(item)
            }
        }
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(width, forKey: .width)
        try values.encode(depth, forKey: .depth)
        try values.encode(zones, forKey: .zones)
        try values.encode(items.map(SavedItem.known) + unknownItems.map(SavedItem.unknown), forKey: .items)
    }
}

extension RoomLayout.Item {
    /// 回転を含めた占有範囲の半分
    var halfExtents: SIMD2<Float> {
        let size = kind.footprint / 2
        let c = abs(cos(turn)), s = abs(sin(turn))
        return [size.x * c + size.y * s, size.x * s + size.y * c]
    }
}

// MARK: - 見本

extension RoomLayout {
    enum Preset: String, CaseIterable, Identifiable {
        case initial, wide, square

        var id: String { rawValue }
        var name: String {
            switch self {
            case .initial: "縦長のおへや"
            case .wide: "横長のおへや"
            case .square: "広いおへや"
            }
        }

        var layout: RoomLayout {
            switch self {
            case .initial: .initial
            case .wide: .wide
            case .square: .square
            }
        }
    }

    private static let quarter = Float.pi / 2

    /// はじめて使うときの部屋。居室は約6畳
    static var initial: RoomLayout {
        var layout = RoomLayout(width: 3.426, depth: 6, zones: [
            Zone(kind: .desk, x: 0, z: 0, width: 3.426, depth: 0.774),
            Zone(kind: .floor, x: 0, z: 0.774, width: 3.426, depth: 1.026),
            Zone(kind: .bed, x: 0, z: 1.8, width: 3.426, depth: 0.774),
            // 廊下に面したキッチン。前に立つ床も一緒に掃除するので、流し台より広く取る
            Zone(kind: .kitchen, x: 2.026, z: 2.574, width: 1.4, depth: 2.2),
            Zone(kind: .bath, x: 0, z: 2.574, width: 1.716, depth: 1.71),
            Zone(kind: .toilet, x: 0, z: 4.284, width: 1.716, depth: 1.716),
        ], items: [])
        func at(_ kind: AreaKind, _ u: Float, _ v: Float) -> SIMD2<Float> { layout.zone(kind)?.point(u, v) ?? .zero }
        let hallX = (at(.bath, 1, 0).x + layout.width) / 2, hallZ = at(.bath, 0, 0).y
        layout.items = [
            Item(.desk, at(.desk, 0.35, 0.46)), Item(.chair, at(.desk, 0.32, 0.98), turn: 0.35),
            Item(.bookshelf, at(.desk, 0.83, 0.24)),
            Item(.rug, at(.floor, 0.5, 0.56)), Item(.lowTable, at(.floor, 0.55, 0.56)),
            Item(.beanbag, at(.floor, 0.87, 0.44)), Item(.plant, at(.floor, 0.055, 0.30)),
            Item(.bed, at(.bed, 0.31, 0.5)), Item(.sideTable, at(.bed, 0.72, 0.36)), Item(.basket, at(.bed, 0.91, 0.46)),
            Item(.kitchen, [layout.width - 0.30, hallZ + 1.36], turn: -quarter), Item(.fridge, [layout.width - 0.31, hallZ + 0.30], turn: -quarter),
            Item(.tub, at(.bath, 0.26, 0.5)), Item(.bathStool, at(.bath, 0.74, 0.50)), Item(.bucket, at(.bath, 0.80, 0.29)),
            Item(.bathRack, at(.bath, 0.72, 0.09)), Item(.mat, at(.bath, 0.77, 0.80), swatch: 4),
            Item(.mat, at(.toilet, 0.46, 0.56), swatch: 1), Item(.toilet, at(.toilet, 0.23, 0.56)),
            Item(.basin, at(.toilet, 0.66, 0.16)), Item(.rolls, at(.toilet, 0.14, 0.90)), Item(.trashBin, at(.toilet, 0.40, 0.92)),
            Item(.entrance, [hallX, layout.depth - 0.58]),
            Item(.runner, [hallX - 0.32, hallZ + 1.25]),
            Item(.shoeCabinet, [layout.width - 0.18, layout.depth - 0.62], turn: -quarter),
            Item(.mat, [hallX - 0.12, layout.depth - 0.34], swatch: 5),
            Item(.shoes, [hallX - 0.16, layout.depth - 0.80]),
        ].map { layout.settled($0, wallSnap: 0) }
        return layout
    }

    private static var wide: RoomLayout {
        var layout = RoomLayout(width: 5.6, depth: 3.9, zones: [
            Zone(kind: .desk, x: 1.7, z: 0, width: 2.5, depth: 0.9),
            Zone(kind: .floor, x: 1.7, z: 0.9, width: 2.5, depth: 3.0),
            Zone(kind: .bed, x: 4.2, z: 0, width: 1.4, depth: 2.3),
            Zone(kind: .kitchen, x: 4.2, z: 2.3, width: 1.4, depth: 1.6),
            Zone(kind: .bath, x: 0, z: 0, width: 1.7, depth: 1.6),
            Zone(kind: .toilet, x: 0, z: 1.6, width: 1.7, depth: 1.2),
        ], items: [])
        layout.items = [
            Item(.desk, [2.95, 0.36]), Item(.chair, [2.9, 0.92], turn: -0.3),
            Item(.rug, [2.95, 2.25]), Item(.lowTable, [2.95, 2.25]), Item(.sofa, [2.95, 3.45], turn: .pi, swatch: 5),
            Item(.bookshelf, [1.90, 1.75], turn: quarter), Item(.floorLamp, [1.98, 3.55]),
            Item(.bed, [5.15, 1.08], turn: -quarter, swatch: 4), Item(.sideTable, [4.50, 0.28]),
            Item(.kitchen, [5.30, 3.12], turn: -quarter), Item(.fridge, [4.58, 3.59], turn: .pi), Item(.plant, [3.95, 1.15]),
            Item(.tub, [0.46, 0.80]), Item(.bathStool, [1.22, 0.62]), Item(.bucket, [1.38, 0.30]),
            Item(.toilet, [0.41, 2.2]), Item(.basin, [1.15, 1.84]), Item(.mat, [0.95, 2.35], swatch: 2),
            Item(.entrance, [0.85, 3.34]), Item(.shoes, [0.75, 3.15]), Item(.mat, [0.8, 3.62], swatch: 5),
        ].map { layout.settled($0, wallSnap: 0) }
        return layout
    }

    private static var square: RoomLayout {
        var layout = RoomLayout(width: 5.0, depth: 5.2, zones: [
            Zone(kind: .desk, x: 0, z: 0, width: 2.6, depth: 1.0),
            Zone(kind: .floor, x: 0, z: 1.0, width: 3.0, depth: 2.6),
            Zone(kind: .bed, x: 2.6, z: 0, width: 2.4, depth: 1.0),
            Zone(kind: .kitchen, x: 0, z: 3.6, width: 1.6, depth: 1.6),
            Zone(kind: .bath, x: 3.3, z: 1.7, width: 1.7, depth: 1.8),
            Zone(kind: .toilet, x: 3.3, z: 3.5, width: 1.7, depth: 1.7),
        ], items: [])
        layout.items = [
            Item(.desk, [1.0, 0.36], swatch: 8), Item(.chair, [1.0, 0.94], turn: 0.2, swatch: 1), Item(.bookshelf, [2.35, 0.20]),
            Item(.bed, [3.95, 0.42], swatch: 2), Item(.sideTable, [2.88, 0.85]),
            Item(.roundRug, [1.55, 2.35], swatch: 0), Item(.lowTable, [1.55, 2.35]), Item(.sofa, [0.42, 2.35], turn: quarter, swatch: 3),
            Item(.tvStand, [2.78, 2.35], turn: -quarter), Item(.plant, [0.4, 1.25]), Item(.floorLamp, [0.32, 3.35]),
            Item(.tub, [4.55, 2.6]), Item(.bathStool, [3.80, 2.35]), Item(.bucket, [3.72, 2.0]), Item(.washer, [3.66, 3.15]),
            Item(.toilet, [4.58, 4.45], turn: .pi), Item(.basin, [4.10, 3.74]), Item(.mat, [4.2, 4.5], swatch: 1),
            Item(.kitchen, [0.85, 4.86], turn: .pi), Item(.fridge, [0.36, 4.1], turn: quarter),
            Item(.entrance, [2.4, 4.62]), Item(.shoes, [2.3, 4.4]), Item(.mat, [2.4, 4.92], swatch: 5),
        ].map { layout.settled($0, wallSnap: 0) }
        return layout
    }
}
