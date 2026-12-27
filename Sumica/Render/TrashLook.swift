/// ごみの種類ごとの色と絵。アプリとウィジェットで同じものを使う
extension TrashKind {
    /// 床の線と、まとめた袋の口の色
    var color: RGB {
        switch self {
        case .burnable: Palette.tomato
        case .plastic: Palette.marigold
        case .bottles: Palette.teal
        case .paper: Palette.oak
        case .nonBurnable: Palette.denim
        }
    }

    var symbol: String {
        switch self {
        case .burnable: "flame.fill"
        case .plastic: "takeoutbag.and.cup.and.straw.fill"
        case .bottles: "waterbottle.fill"
        case .paper: "newspaper.fill"
        case .nonBurnable: "frying.pan.fill"
        }
    }
}
