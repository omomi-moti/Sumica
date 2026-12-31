import Testing
import UIKit
@testable import Sumica

/// 家具の種類と、その形違い
@MainActor
struct FurnitureKindTests {
    /// 部屋の記録に書かれている名前。足すのはよいが、消したり変えたりすると、その家具が以前の部屋から消える
    private static let saved = [
        "desk", "writingDesk", "standingDesk",
        "chair", "woodChair", "gamingChair", "stool",
        "bookshelf", "cubeShelf", "ladderShelf",
        "sofa", "couchSofa", "armchair", "lowSofa",
        "lowTable", "kotatsu", "squareTable",
        "beanbag", "floorCushion", "pouf",
        "tvStand", "tvBoard", "wallTV",
        "floorLamp", "arcLamp", "paperLamp", "tripodLamp",
        "bed", "futon", "storageBed", "pipeBed",
        "sideTable", "nightstand", "cTable",
        "clothesRack", "chest", "wardrobe",
        "basket",
        "rug", "roundRug", "runner", "checkRug", "tatamiRug", "furRug",
        "mat",
        "plant", "umbellata", "sansevieria", "cactus",
        "tub", "bathStool", "bucket", "bathRack", "washer",
        "toilet", "basin", "rolls", "trashBin",
        "kitchen", "fridge",
        "entrance", "shoeCabinet", "shoes",
        "gamingDesk", "shellChair", "rockingChair", "steelRack", "cupboard", "leatherSofa",
        "ovalTable", "nestTable", "longCushion", "globeLamp", "slatBed", "doubleBed",
        "trayTable", "drawerCase", "mirrorRack", "laundryWagon", "stripeRug", "flowerRug",
        "stoneMat", "monstera", "clawTub", "hinokiStool", "hinokiPail", "topWasher",
        "pedalBin", "bigFridge", "tallShoeCabinet", "shoeRack", "shoeBench", "rainBoots",
    ]

    @Test func 保存に使う名前を変えない() { #expect(Set(FurnitureKind.allCases.map(\.rawValue)) == Set(Self.saved)) }

    /// 部屋の記録には、色を並びの番号で書いている。途中に足したり並べ替えたりすると、以前の部屋の色が変わる。足すのは末尾だけ
    @Test func 保存に使う色の番号を変えない() {
        let saved: [RGB] = [
            Palette.tomato, Palette.marigold, Palette.teal, Palette.denim, Palette.blush, Palette.moss,
            Palette.white, Palette.oak, Palette.walnut, RGB(0x9FD0D2), Palette.ink,
        ]
        #expect(Array(Palette.swatches.prefix(saved.count)) == saved)
    }

    @Test func どのまとまりにも家具がある() { #expect(FurnitureFamily.allCases.allSatisfy { !$0.variants.isEmpty }) }

    /// 1.8 を 18 と書いたような間違いは、コンパイルでは見つからない
    @Test(arguments: FurnitureKind.allCases)
    func 大きさと色が使える範囲にある(kind: FurnitureKind) {
        #expect(kind.footprint.min() >= 0.1 && kind.footprint.max() <= 2.2)
        #expect((0.03...2.0).contains(kind.height))
        #expect(kind.defaultSwatch.map(Palette.swatches.indices.contains) ?? true)
    }

    @Test func 名前が重ならない() { #expect(Set(FurnitureKind.allCases.map(\.name)).count == FurnitureKind.allCases.count) }

    /// 足した家具の絵を書き出し忘れると、一覧に空の枠が並ぶ
    @Test(arguments: FurnitureKind.allCases)
    func 一覧に出す絵がある(kind: FurnitureKind) { #expect(UIImage(named: kind.picture) != nil) }

    /// 区画を足し直したとき、形違いのベッドがあるのに、もとのベッドまで増やさない
    @Test func 形違いがあれば同じ役割の家具を足さない() {
        var layout = RoomLayout.initial
        layout.items.removeAll { $0.kind.family == .bed }
        layout.items.append(.init(.futon, [1.2, 2.2]))
        layout.furnish(.bed)
        #expect(layout.items.filter { $0.kind.family == .bed }.map(\.kind) == [.futon])
    }
}
