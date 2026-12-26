import Foundation

/// 部屋について保存するものの全体。区画と間取りがずれないよう、1つの値で持って一度に保存する
struct RoomRecord: Equatable {
    struct Area: Equatable, Identifiable {
        var id = UUID()
        let kind: AreaKind
        /// 汚れを数え始める時刻。片付いていると答えただけでも、汚れていると直したときも動く
        var lastVerifiedCleanAt: Date
        var cleanedCount = 0
        /// 実際に掃除した時刻
        var cleanedAt: Date?
    }

    /// その日に聞いた区画と、答えたかどうか
    struct Day: Codable, Equatable {
        var kind: AreaKind
        var isAnswered = false
        /// 掃除の日に、返事を済ませた場所
        var handled: [AreaKind]?
    }

    var createdAt: Date
    /// `AreaKind` の宣言順に並べる
    var areas: [Area]
    var layout: RoomLayout
    /// 場所ごとの掃除の曜日。決めていない場所は入れない
    var cleaningDays: CleaningSchedule.Days = [:]
    /// 「あとでやる」の約束。場所ごとに1つ
    var promises: [CleaningPromise] = []
    /// 始めたまま、まだ終えていない掃除
    var session: CleaningSession?
    /// 日付（0:00 の秒数）ごとの記録
    var days: [Int: Day] = [:]
}

extension Date {
    /// その日の 0:00 の秒数。日ごとの記録の鍵にする
    var dayKey: Int { Int(Calendar.current.startOfDay(for: self).timeIntervalSince1970) }
}

/// 部屋の記録の置き場所。画面の側は、どこにどう保存しているかを知らない
protocol RoomRepository {
    /// まだ部屋を作っていなければ nil。読めないときは空とみなさず、必ず投げる
    func load() throws -> RoomRecord?
    func save(_ room: RoomRecord) throws
    func delete() throws
}
