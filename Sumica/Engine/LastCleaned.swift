import Foundation

/// はじめて使うときに聞く「最後に掃除したのはいつ」への答え
enum LastCleaned: CaseIterable {
    case today, fewDays, longAgo

    var elapsed: TimeInterval {
        switch self {
        case .today: 0
        case .fewDays: 3 * 86_400
        case .longAgo: 9 * 86_400
        }
    }
}
