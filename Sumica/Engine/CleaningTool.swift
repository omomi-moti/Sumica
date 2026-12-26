/// 掃除に使う道具
enum CleaningTool: CaseIterable {
    case mop, vacuum, sponge
}

extension AreaKind {
    /// 実際の掃除に近い道具を持たせる
    var tool: CleaningTool {
        switch self {
        case .desk: .mop
        case .floor, .bed: .vacuum
        case .kitchen, .bath, .toilet: .sponge
        }
    }
}
