/// 柄ごとの性格。0 から 1
nonisolated struct CatNature: Equatable, Sendable {
    /// 人懐こさ。高いほど、すぐにおなかを見せ、よくこちらを見る
    let affection: Double
    /// 元気さ。高いほど、よく走り回る
    let energy: Double
    /// 用心深さ。高いほど、飛びつく前によくねらう
    let caution: Double
}

nonisolated extension CatKind {
    var nature: CatNature {
        switch self {
        case .grayWhite: CatNature(affection: 0.6, energy: 0.5, caution: 0.5)
        case .white: CatNature(affection: 0.3, energy: 0.4, caution: 0.9)
        case .black: CatNature(affection: 0.8, energy: 0.6, caution: 0.4)
        case .orange: CatNature(affection: 1.0, energy: 0.6, caution: 0.2)
        case .brownTabby: CatNature(affection: 0.4, energy: 1.0, caution: 0.6)
        case .silverTabby: CatNature(affection: 0.4, energy: 0.6, caution: 0.8)
        case .calico: CatNature(affection: 0.2, energy: 0.7, caution: 0.5)
        case .tortoiseshell: CatNature(affection: 0.6, energy: 0.2, caution: 0.6)
        case .tuxedo: CatNature(affection: 0.5, energy: 0.9, caution: 0.1)
        case .siamese: CatNature(affection: 0.9, energy: 0.8, caution: 0.3)
        }
    }
}

/// 猫の過ごし方。時刻と柄で変わる
nonisolated struct CatHabit: Equatable, Sendable {
    /// 1日のうちの、猫の時間割
    enum Period: CaseIterable, Sendable {
        /// 起きて、まず伸びをする
        case morning
        /// 昼寝の時間。すぐに丸くなる
        case day
        case evening
        /// 元気な時間。急に走り回る
        case night
        /// 開いたときには、もう眠っている
        case midnight

        init(hour: Double) {
            self = switch hour {
            case ..<5: .midnight
            case ..<10: .morning
            case ..<16: .day
            case ..<19: .evening
            case ..<24: .night
            default: .midnight
            }
        }
    }

    let period: Period
    let nature: CatNature

    init(_ kind: CatKind, hour: Double) { (period, nature) = (Period(hour: hour), kind.nature) }

    /// 座ってから、香箱を組むまでの秒数
    var loafAfter: Double {
        switch period {
        case .morning, .evening: 12
        case .day: 6
        case .night: 24
        case .midnight: 5
        }
    }
    /// 座ってから、丸まって眠るまでの秒数
    var sleepAfter: Double {
        switch period {
        case .morning: 40
        case .day: 14
        case .evening: 28
        case .night: 60
        case .midnight: 11
        }
    }
    /// 座ってから、ひとりで走り出すまでの秒数。走らない時間と、おとなしい猫なら nil
    var dashAfter: Double? { period == .night && nature.energy > 0.3 ? 14 - 9 * nature.energy : nil }
    /// なで続けて、おなかを見せるまでの秒数
    var bellyAfter: Double { 5.5 - 3.5 * nature.affection }
    /// 飛びつく前に、お尻を振る回数
    var wiggles: Int { 3 + Int(5 * nature.caution) }
    /// 見回すうち、こちらを見る割合
    var glances: Double { 0.25 + 0.55 * nature.affection }
}
