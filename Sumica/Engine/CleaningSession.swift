import Foundation

/// 始めたまま、まだ終えていない掃除。途中でアプリが終了しても、次に開いたときに続きから始められる
struct CleaningSession: Codable, Equatable {
    /// これより前に始めた掃除は、終わりの押し忘れとみなして続けない
    static let limit: TimeInterval = 3 * 3_600

    let kind: AreaKind
    let startedAt: Date

    func isResumable(now: Date) -> Bool { (0..<Self.limit).contains(now.timeIntervalSince(startedAt)) }
}
