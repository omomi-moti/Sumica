import Foundation
import simd

/// 家具の種類と、置くときに使う大きさ。形は `Render/Furniture.swift` で組み立てる
enum FurnitureKind: String, Codable, CaseIterable {
    case desk, chair, bookshelf, sofa, lowTable, beanbag, tvStand, floorLamp
    case bed, sideTable, clothesRack, basket
    case rug, roundRug, runner, mat, plant
    case tub, bathStool, bucket, bathRack, washer
    case toilet, basin, rolls, trashBin
    case kitchen, fridge
    case entrance, shoeCabinet, shoes

    var name: String {
        switch self {
        case .desk: "デスク"
        case .chair: "椅子"
        case .bookshelf: "本棚"
        case .sofa: "ソファ"
        case .lowTable: "ローテーブル"
        case .beanbag: "クッションソファ"
        case .tvStand: "テレビ"
        case .floorLamp: "フロアライト"
        case .bed: "ベッド"
        case .sideTable: "サイドテーブル"
        case .clothesRack: "ハンガーラック"
        case .basket: "ランドリーかご"
        case .rug: "ラグ"
        case .roundRug: "丸いラグ"
        case .runner: "細長いラグ"
        case .mat: "マット"
        case .plant: "観葉植物"
        case .tub: "浴槽"
        case .bathStool: "お風呂の椅子"
        case .bucket: "洗面器"
        case .bathRack: "ボトルラック"
        case .washer: "洗濯機"
        case .toilet: "トイレ"
        case .basin: "洗面台"
        case .rolls: "トイレットペーパー"
        case .trashBin: "ごみ箱"
        case .kitchen: "キッチン"
        case .fridge: "冷蔵庫"
        case .entrance: "玄関"
        case .shoeCabinet: "靴箱"
        case .shoes: "靴"
        }
    }

    var symbol: String {
        switch self {
        case .desk: "desktopcomputer"
        case .chair: "chair"
        case .bookshelf: "books.vertical"
        case .sofa: "sofa"
        case .lowTable: "table.furniture"
        case .beanbag: "chair.lounge"
        case .tvStand: "tv"
        case .floorLamp: "lamp.floor"
        case .bed: "bed.double"
        case .sideTable: "lamp.table"
        case .clothesRack: "hanger"
        case .basket: "basket"
        case .rug: "capsule"
        case .roundRug: "circle"
        case .runner: "rectangle.portrait"
        case .mat: "rectangle"
        case .plant: "leaf"
        case .tub: "bathtub"
        case .bathStool: "cylinder"
        case .bucket: "drop"
        case .bathRack: "bubbles.and.sparkles"
        case .washer: "washer"
        case .toilet: "toilet"
        case .basin: "sink"
        case .rolls: "scroll"
        case .trashBin: "trash"
        case .kitchen: "cooktop"
        case .fridge: "refrigerator"
        case .entrance: "door.left.hand.open"
        case .shoeCabinet: "cabinet"
        case .shoes: "shoe"
        }
    }

    /// 回していないときの幅と奥行き（メートル）
    var footprint: SIMD2<Float> {
        switch self {
        case .desk: [1.70, 0.64]
        case .chair: [0.50, 0.50]
        case .bookshelf: [0.87, 0.31]
        case .sofa: [1.60, 0.76]
        case .lowTable: [0.54, 0.54]
        case .beanbag: [0.74, 0.72]
        case .tvStand: [1.20, 0.36]
        case .floorLamp: [0.36, 0.36]
        case .bed: [2.06, 0.75]
        case .sideTable: [0.40, 0.40]
        case .clothesRack: [1.00, 0.40]
        case .basket: [0.43, 0.43]
        case .rug: [2.15, 0.78]
        case .roundRug: [1.50, 1.50]
        case .runner: [0.62, 1.50]
        case .mat: [0.68, 0.46]
        case .plant: [0.42, 0.42]
        case .tub: [0.80, 1.42]
        case .bathStool: [0.30, 0.30]
        case .bucket: [0.24, 0.24]
        case .bathRack: [0.52, 0.15]
        case .washer: [0.58, 0.58]
        case .toilet: [0.76, 0.46]
        case .basin: [0.66, 0.40]
        case .rolls: [0.26, 0.13]
        case .trashBin: [0.19, 0.19]
        case .kitchen: [1.50, 0.56]
        case .fridge: [0.56, 0.58]
        case .entrance: [1.60, 1.10]
        case .shoeCabinet: [0.90, 0.35]
        case .shoes: [0.34, 0.32]
        }
    }

    /// つかむときの当たり判定に使う高さ
    var height: Float {
        switch self {
        case .rug, .roundRug, .runner, .mat, .entrance: 0.03
        case .shoes, .bucket: 0.14
        case .rolls: 0.24
        case .trashBin, .bathStool: 0.26
        case .lowTable: 0.34
        case .basket: 0.48
        case .beanbag, .bathRack: 0.60
        case .tub: 0.66
        case .sideTable, .toilet: 0.70
        case .sofa, .basin: 0.78
        case .bed: 0.82
        case .washer: 0.88
        case .tvStand, .plant, .chair: 1.00
        case .kitchen, .shoeCabinet: 1.08
        case .desk: 1.30
        case .clothesRack, .fridge: 1.38
        case .floorLamp: 1.45
        case .bookshelf: 1.58
        }
    }

    var isFlat: Bool { height < 0.05 }

    /// 足したときに置きたい区画
    var homeZone: AreaKind? {
        switch self {
        case .tub, .bathStool, .bucket, .bathRack: .bath
        case .toilet, .basin, .rolls: .toilet
        case .kitchen, .fridge: .kitchen
        default: nil
        }
    }

    /// 色を変えない家具では nil
    var defaultSwatch: Int? {
        switch self {
        case .desk, .lowTable, .bookshelf, .tvStand, .shoeCabinet: 7
        case .chair, .shoes: 0
        case .rug: 2
        case .roundRug, .sofa: 5
        case .runner: 4
        case .mat, .bucket, .floorLamp: 1
        case .beanbag, .bed: 3
        case .plant, .fridge, .washer, .tub: 6
        case .kitchen, .trashBin: 2
        case .basket, .clothesRack: 4
        case .bathStool: 9
        case .sideTable, .bathRack, .toilet, .basin, .rolls, .entrance: nil
        }
    }
}
