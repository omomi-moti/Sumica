import Foundation
import simd

/// 家具の種類。名前はそのまま部屋の記録に保存されるので、あとから変えない（変えると、以前の部屋を開けなくなる）。
///
/// 家具を足すとき:
/// 1. ここに `case` を足し、下の表に1行書く
/// 2. `Render/` で形を作る（ここまでは、忘れるとコンパイルが通らない）
/// 3. 一覧の絵と `docs/furniture.md` を書き出し直す（忘れるとテストが落ちる。手順は docs/architecture.md §3）
///
/// 同じ種類の中では、書いた順に一覧へ並ぶ。先頭がもとの形
enum FurnitureKind: String, Codable, CaseIterable {
    case desk, writingDesk, standingDesk, gamingDesk
    case chair, woodChair, gamingChair, stool, shellChair, rockingChair
    case bookshelf, cubeShelf, ladderShelf, steelRack, cupboard
    case sofa, couchSofa, armchair, lowSofa, leatherSofa
    case lowTable, kotatsu, squareTable, ovalTable, nestTable
    case beanbag, floorCushion, pouf, longCushion
    case tvStand, tvBoard, wallTV
    case floorLamp, arcLamp, paperLamp, tripodLamp, globeLamp
    case bed, futon, storageBed, pipeBed, slatBed, doubleBed
    case sideTable, nightstand, cTable, trayTable
    case clothesRack, chest, wardrobe, drawerCase, mirrorRack
    case basket, laundryWagon
    case rug, roundRug, runner, checkRug, tatamiRug, furRug, stripeRug, flowerRug
    case mat, stoneMat
    case plant, umbellata, sansevieria, cactus, monstera
    case tub, clawTub
    case bathStool, hinokiStool
    case bucket, hinokiPail
    case bathRack
    case washer, topWasher
    case toilet, basin, rolls
    case trashBin, pedalBin
    case kitchen
    case fridge, bigFridge
    case entrance
    case shoeCabinet, tallShoeCabinet, shoeRack, shoeBench
    case shoes, rainBoots
}

/// 家具1件の情報。
/// 書き忘れをコンパイルで見つけるため、既定値は付けず、`let` で持つ（`var` の Optional は、書かなくても通ってしまう）
struct FurnitureSpec {
    let name: String
    let family: FurnitureFamily
    let symbol: String
    /// 回していないときの幅と奥行き（メートル）
    let footprint: SIMD2<Float>
    /// つかむときの当たり判定に使う高さ
    let height: Float
    /// 最初の色。`Palette.swatches` の番号で、色を変えない家具では nil
    let swatch: Int?
}

extension FurnitureKind {
    /// 家具の表。1件1行で、`default` は使わない
    var spec: FurnitureSpec {
        switch self {
        case .desk: .init(name: "デスク", family: .desk, symbol: "desktopcomputer", footprint: [1.70, 0.64], height: 1.30, swatch: 7)
        case .writingDesk: .init(name: "引き出しデスク", family: .desk, symbol: "desktopcomputer", footprint: [1.00, 0.50], height: 1.10, swatch: 7)
        case .standingDesk: .init(name: "昇降デスク", family: .desk, symbol: "desktopcomputer", footprint: [1.20, 0.60], height: 1.28, swatch: 8)
        case .gamingDesk: .init(name: "ゲーミングデスク", family: .desk, symbol: "desktopcomputer", footprint: [1.40, 0.60], height: 1.20, swatch: 10)

        case .chair: .init(name: "椅子", family: .chair, symbol: "chair", footprint: [0.50, 0.50], height: 1.00, swatch: 0)
        case .woodChair: .init(name: "木の椅子", family: .chair, symbol: "chair", footprint: [0.46, 0.48], height: 0.92, swatch: 2)
        case .gamingChair: .init(name: "ゲーミングチェア", family: .chair, symbol: "chair", footprint: [0.64, 0.62], height: 1.28, swatch: 0)
        case .stool: .init(name: "スツール", family: .chair, symbol: "chair", footprint: [0.36, 0.36], height: 0.46, swatch: 7)
        case .shellChair: .init(name: "シェルチェア", family: .chair, symbol: "chair", footprint: [0.48, 0.50], height: 0.82, swatch: 2)
        case .rockingChair: .init(name: "ロッキングチェア", family: .chair, symbol: "chair", footprint: [0.60, 0.88], height: 1.06, swatch: 5)

        case .bookshelf: .init(name: "本棚", family: .shelf, symbol: "books.vertical", footprint: [0.87, 0.31], height: 1.58, swatch: 7)
        case .cubeShelf: .init(name: "キューブ棚", family: .shelf, symbol: "books.vertical", footprint: [1.14, 0.32], height: 0.98, swatch: 6)
        case .ladderShelf: .init(name: "ラダーシェルフ", family: .shelf, symbol: "books.vertical", footprint: [0.64, 0.42], height: 1.58, swatch: 8)
        case .steelRack: .init(name: "スチールラック", family: .shelf, symbol: "books.vertical", footprint: [0.90, 0.36], height: 1.76, swatch: 3)
        case .cupboard: .init(name: "食器棚", family: .shelf, symbol: "books.vertical", footprint: [0.80, 0.40], height: 1.52, swatch: 7)

        case .sofa: .init(name: "ソファ", family: .sofa, symbol: "sofa", footprint: [1.60, 0.76], height: 0.78, swatch: 5)
        case .couchSofa: .init(name: "カウチソファ", family: .sofa, symbol: "sofa", footprint: [1.80, 1.30], height: 0.80, swatch: 3)
        case .armchair: .init(name: "1人掛けソファ", family: .sofa, symbol: "sofa", footprint: [0.74, 0.74], height: 0.80, swatch: 1)
        case .lowSofa: .init(name: "ローソファ", family: .sofa, symbol: "sofa", footprint: [1.40, 0.84], height: 0.80, swatch: 6)
        case .leatherSofa: .init(name: "革のソファ", family: .sofa, symbol: "sofa", footprint: [1.66, 0.80], height: 0.78, swatch: 8)

        case .lowTable: .init(name: "ローテーブル", family: .lowTable, symbol: "table.furniture", footprint: [0.54, 0.54], height: 0.34, swatch: 7)
        case .kotatsu: .init(name: "こたつ", family: .lowTable, symbol: "table.furniture", footprint: [1.16, 1.16], height: 0.50, swatch: 0)
        case .squareTable: .init(name: "棚つきテーブル", family: .lowTable, symbol: "table.furniture", footprint: [0.92, 0.50], height: 0.50, swatch: 7)
        case .ovalTable: .init(name: "楕円のテーブル", family: .lowTable, symbol: "table.furniture", footprint: [1.00, 0.54], height: 0.50, swatch: 8)
        case .nestTable: .init(name: "重ねテーブル", family: .lowTable, symbol: "table.furniture", footprint: [0.94, 0.56], height: 0.74, swatch: 7)

        case .beanbag: .init(name: "クッションソファ", family: .cushion, symbol: "chair.lounge", footprint: [0.74, 0.72], height: 0.60, swatch: 3)
        case .floorCushion: .init(name: "座布団", family: .cushion, symbol: "chair.lounge", footprint: [0.56, 0.56], height: 0.14, swatch: 5)
        case .pouf: .init(name: "ニットクッション", family: .cushion, symbol: "chair.lounge", footprint: [0.50, 0.50], height: 0.34, swatch: 4)
        case .longCushion: .init(name: "長いクッション", family: .cushion, symbol: "chair.lounge", footprint: [0.62, 1.20], height: 0.48, swatch: 1)

        case .tvStand: .init(name: "テレビ", family: .tv, symbol: "tv", footprint: [1.20, 0.36], height: 1.00, swatch: 7)
        case .tvBoard: .init(name: "大きなテレビ", family: .tv, symbol: "tv", footprint: [1.70, 0.40], height: 1.20, swatch: 8)
        case .wallTV: .init(name: "壁寄せテレビ", family: .tv, symbol: "tv", footprint: [1.06, 0.38], height: 1.42, swatch: 8)

        case .floorLamp: .init(name: "フロアライト", family: .light, symbol: "lamp.floor", footprint: [0.36, 0.36], height: 1.45, swatch: 1)
        case .arcLamp: .init(name: "アーチライト", family: .light, symbol: "lamp.floor", footprint: [1.10, 0.34], height: 1.64, swatch: 6)
        case .paperLamp: .init(name: "和紙ライト", family: .light, symbol: "lamp.floor", footprint: [0.34, 0.34], height: 1.10, swatch: nil)
        case .tripodLamp: .init(name: "三脚ライト", family: .light, symbol: "lamp.floor", footprint: [0.54, 0.54], height: 1.45, swatch: 6)
        case .globeLamp: .init(name: "まるいライト", family: .light, symbol: "lamp.floor", footprint: [0.44, 0.30], height: 1.42, swatch: nil)

        case .bed: .init(name: "ベッド", family: .bed, symbol: "bed.double", footprint: [2.06, 0.75], height: 0.82, swatch: 3)
        case .futon: .init(name: "布団", family: .bed, symbol: "bed.double", footprint: [2.04, 0.92], height: 0.28, swatch: 3)
        case .storageBed: .init(name: "収納ベッド", family: .bed, symbol: "bed.double", footprint: [2.10, 0.92], height: 1.00, swatch: 2)
        case .pipeBed: .init(name: "パイプベッド", family: .bed, symbol: "bed.double", footprint: [2.06, 0.90], height: 0.98, swatch: 4)
        case .slatBed: .init(name: "すのこベッド", family: .bed, symbol: "bed.double", footprint: [2.08, 0.92], height: 0.80, swatch: 5)
        case .doubleBed: .init(name: "ダブルベッド", family: .bed, symbol: "bed.double", footprint: [2.10, 1.40], height: 0.88, swatch: 3)

        case .sideTable: .init(name: "サイドテーブル", family: .sideTable, symbol: "lamp.table", footprint: [0.40, 0.40], height: 0.70, swatch: nil)
        case .nightstand: .init(name: "ナイトテーブル", family: .sideTable, symbol: "lamp.table", footprint: [0.44, 0.38], height: 0.80, swatch: 7)
        case .cTable: .init(name: "コの字テーブル", family: .sideTable, symbol: "lamp.table", footprint: [0.46, 0.34], height: 0.70, swatch: 7)
        case .trayTable: .init(name: "トレーテーブル", family: .sideTable, symbol: "lamp.table", footprint: [0.42, 0.42], height: 0.75, swatch: 2)

        case .clothesRack: .init(name: "ハンガーラック", family: .closet, symbol: "hanger", footprint: [1.00, 0.40], height: 1.38, swatch: 4)
        case .chest: .init(name: "チェスト", family: .closet, symbol: "hanger", footprint: [0.80, 0.42], height: 1.20, swatch: 7)
        case .wardrobe: .init(name: "洋服だんす", family: .closet, symbol: "hanger", footprint: [0.84, 0.54], height: 1.64, swatch: 8)
        case .drawerCase: .init(name: "引き出しケース", family: .closet, symbol: "hanger", footprint: [0.78, 0.42], height: 0.98, swatch: 4)
        case .mirrorRack: .init(name: "鏡つきハンガー", family: .closet, symbol: "hanger", footprint: [0.72, 0.46], height: 1.62, swatch: 1)

        case .basket: .init(name: "ランドリーかご", family: .basket, symbol: "basket", footprint: [0.43, 0.43], height: 0.48, swatch: 4)
        case .laundryWagon: .init(name: "ランドリーワゴン", family: .basket, symbol: "basket", footprint: [0.44, 0.40], height: 0.88, swatch: 2)

        case .rug: .init(name: "ラグ", family: .rug, symbol: "capsule", footprint: [2.15, 0.78], height: 0.03, swatch: 2)
        case .roundRug: .init(name: "丸いラグ", family: .rug, symbol: "circle", footprint: [1.50, 1.50], height: 0.03, swatch: 5)
        case .runner: .init(name: "細長いラグ", family: .rug, symbol: "rectangle.portrait", footprint: [0.62, 1.50], height: 0.03, swatch: 4)
        case .checkRug: .init(name: "市松ラグ", family: .rug, symbol: "capsule", footprint: [1.60, 1.20], height: 0.03, swatch: 10)
        case .tatamiRug: .init(name: "い草ラグ", family: .rug, symbol: "capsule", footprint: [1.72, 1.72], height: 0.03, swatch: nil)
        case .furRug: .init(name: "ムートンラグ", family: .rug, symbol: "capsule", footprint: [1.14, 0.78], height: 0.03, swatch: 6)
        case .stripeRug: .init(name: "しましまラグ", family: .rug, symbol: "capsule", footprint: [1.70, 1.10], height: 0.03, swatch: 3)
        case .flowerRug: .init(name: "お花のラグ", family: .rug, symbol: "circle", footprint: [1.30, 1.30], height: 0.03, swatch: 4)

        case .mat: .init(name: "マット", family: .mat, symbol: "rectangle", footprint: [0.68, 0.46], height: 0.03, swatch: 1)
        case .stoneMat: .init(name: "珪藻土マット", family: .mat, symbol: "rectangle", footprint: [0.60, 0.40], height: 0.03, swatch: nil)

        case .plant: .init(name: "観葉植物", family: .plant, symbol: "leaf", footprint: [0.42, 0.42], height: 1.00, swatch: 6)
        case .umbellata: .init(name: "ウンベラータ", family: .plant, symbol: "leaf", footprint: [0.42, 0.42], height: 1.58, swatch: 6)
        case .sansevieria: .init(name: "サンスベリア", family: .plant, symbol: "leaf", footprint: [0.34, 0.34], height: 0.92, swatch: 2)
        case .cactus: .init(name: "サボテン", family: .plant, symbol: "leaf", footprint: [0.34, 0.34], height: 0.98, swatch: 0)
        case .monstera: .init(name: "モンステラ", family: .plant, symbol: "leaf", footprint: [0.42, 0.42], height: 0.92, swatch: 6)

        case .tub: .init(name: "浴槽", family: .tub, symbol: "bathtub", footprint: [0.80, 1.42], height: 0.66, swatch: 6)
        case .clawTub: .init(name: "猫足バスタブ", family: .tub, symbol: "bathtub", footprint: [0.80, 1.42], height: 0.64, swatch: 6)
        case .bathStool: .init(name: "お風呂の椅子", family: .bathStool, symbol: "cylinder", footprint: [0.30, 0.30], height: 0.26, swatch: 9)
        case .hinokiStool: .init(name: "ひのきの椅子", family: .bathStool, symbol: "cylinder", footprint: [0.32, 0.24], height: 0.24, swatch: nil)
        case .bucket: .init(name: "洗面器", family: .bucket, symbol: "drop", footprint: [0.24, 0.24], height: 0.14, swatch: 1)
        case .hinokiPail: .init(name: "ひのきの桶", family: .bucket, symbol: "drop", footprint: [0.26, 0.24], height: 0.18, swatch: nil)
        case .bathRack: .init(name: "ボトルラック", family: .bathRack, symbol: "bubbles.and.sparkles", footprint: [0.52, 0.15], height: 0.60, swatch: nil)
        case .washer: .init(name: "洗濯機", family: .washer, symbol: "washer", footprint: [0.58, 0.58], height: 0.88, swatch: 6)
        case .topWasher: .init(name: "縦型洗濯機", family: .washer, symbol: "washer", footprint: [0.56, 0.58], height: 0.98, swatch: 6)
        case .toilet: .init(name: "トイレ", family: .toilet, symbol: "toilet", footprint: [0.76, 0.46], height: 0.70, swatch: nil)
        case .basin: .init(name: "洗面台", family: .basin, symbol: "sink", footprint: [0.66, 0.40], height: 0.78, swatch: nil)
        case .rolls: .init(name: "トイレットペーパー", family: .rolls, symbol: "scroll", footprint: [0.26, 0.13], height: 0.24, swatch: nil)
        case .trashBin: .init(name: "ごみ箱", family: .trashBin, symbol: "trash", footprint: [0.19, 0.19], height: 0.26, swatch: 2)
        case .pedalBin: .init(name: "ペダルごみ箱", family: .trashBin, symbol: "trash", footprint: [0.30, 0.34], height: 0.62, swatch: 6)
        case .kitchen: .init(name: "キッチン", family: .kitchen, symbol: "cooktop", footprint: [1.50, 0.56], height: 1.08, swatch: 2)
        case .fridge: .init(name: "冷蔵庫", family: .fridge, symbol: "refrigerator", footprint: [0.56, 0.58], height: 1.38, swatch: 6)
        case .bigFridge: .init(name: "大きな冷蔵庫", family: .fridge, symbol: "refrigerator", footprint: [0.68, 0.66], height: 1.70, swatch: 6)
        case .entrance: .init(name: "玄関", family: .entrance, symbol: "door.left.hand.open", footprint: [1.60, 1.10], height: 0.03, swatch: nil)
        case .shoeCabinet: .init(name: "靴箱", family: .shoeCabinet, symbol: "cabinet", footprint: [0.90, 0.35], height: 1.08, swatch: 7)
        case .tallShoeCabinet: .init(name: "背の高い靴箱", family: .shoeCabinet, symbol: "cabinet", footprint: [0.80, 0.36], height: 1.62, swatch: 7)
        case .shoeRack: .init(name: "シューズラック", family: .shoeCabinet, symbol: "cabinet", footprint: [0.74, 0.30], height: 0.66, swatch: 7)
        case .shoeBench: .init(name: "ベンチつき靴箱", family: .shoeCabinet, symbol: "cabinet", footprint: [0.90, 0.34], height: 0.48, swatch: 5)
        case .shoes: .init(name: "靴", family: .shoes, symbol: "shoe", footprint: [0.34, 0.32], height: 0.14, swatch: 0)
        case .rainBoots: .init(name: "長靴", family: .shoes, symbol: "shoe", footprint: [0.32, 0.32], height: 0.30, swatch: 1)
        }
    }

    var name: String { spec.name }
    var family: FurnitureFamily { spec.family }
    var symbol: String { spec.symbol }
    var footprint: SIMD2<Float> { spec.footprint }
    var height: Float { spec.height }
    var defaultSwatch: Int? { spec.swatch }
    var homeZone: AreaKind? { family.spec.home }
    var isFlat: Bool { height < 0.05 }
}

/// 家具のまとまり。一覧はこの順に並ぶ。部屋での役割（猫が乗るなど）は、形ごとではなくこちらで決める
enum FurnitureFamily: CaseIterable {
    case desk, chair, shelf, sofa, lowTable, cushion, tv, light
    case bed, sideTable, closet, basket
    case rug, mat, plant
    case tub, bathStool, bucket, bathRack, washer
    case toilet, basin, rolls, trashBin
    case kitchen, fridge
    case entrance, shoeCabinet, shoes

    struct Spec {
        let name: String
        /// 足したときに置きたい区画
        let home: AreaKind?
        /// 猫が上に乗って座る
        let catSits: Bool
    }

    var spec: Spec {
        switch self {
        case .desk: .init(name: "デスク", home: nil, catSits: false)
        case .chair: .init(name: "椅子", home: nil, catSits: false)
        case .shelf: .init(name: "棚", home: nil, catSits: false)
        case .sofa: .init(name: "ソファ", home: nil, catSits: true)
        case .lowTable: .init(name: "ローテーブル", home: nil, catSits: false)
        case .cushion: .init(name: "クッション", home: nil, catSits: false)
        case .tv: .init(name: "テレビ", home: nil, catSits: false)
        case .light: .init(name: "ライト", home: nil, catSits: false)
        case .bed: .init(name: "ベッド", home: nil, catSits: true)
        case .sideTable: .init(name: "サイドテーブル", home: nil, catSits: false)
        case .closet: .init(name: "服の収納", home: nil, catSits: false)
        case .basket: .init(name: "ランドリーかご", home: nil, catSits: false)
        case .rug: .init(name: "ラグ", home: nil, catSits: false)
        case .mat: .init(name: "マット", home: nil, catSits: false)
        case .plant: .init(name: "観葉植物", home: nil, catSits: false)
        case .tub: .init(name: "浴槽", home: .bath, catSits: false)
        case .bathStool: .init(name: "お風呂の椅子", home: .bath, catSits: false)
        case .bucket: .init(name: "洗面器", home: .bath, catSits: false)
        case .bathRack: .init(name: "ボトルラック", home: .bath, catSits: false)
        case .washer: .init(name: "洗濯機", home: nil, catSits: false)
        case .toilet: .init(name: "トイレ", home: .toilet, catSits: false)
        case .basin: .init(name: "洗面台", home: .toilet, catSits: false)
        case .rolls: .init(name: "トイレットペーパー", home: .toilet, catSits: false)
        case .trashBin: .init(name: "ごみ箱", home: nil, catSits: false)
        case .kitchen: .init(name: "キッチン", home: .kitchen, catSits: false)
        case .fridge: .init(name: "冷蔵庫", home: .kitchen, catSits: false)
        case .entrance: .init(name: "玄関", home: nil, catSits: false)
        case .shoeCabinet: .init(name: "靴箱", home: nil, catSits: false)
        case .shoes: .init(name: "靴", home: nil, catSits: false)
        }
    }

    /// 選べる形。先頭がもとの形
    var variants: [FurnitureKind] { Self.members[self] ?? [] }
    private static let members = Dictionary(grouping: FurnitureKind.allCases, by: \.family)
}
