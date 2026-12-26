import Foundation

/// これから送る通知を決める。朝に1通、夜に1通まで。同じ朝の掃除とごみは1通にまとめる
enum NoticePlan {
    /// iOS が予約できるのは64通まで。1日2通で28日先まで積む
    static let horizon = 28
    /// これより先まで収集がないごみは、次の日付を添える
    private static let rareAfter = 10

    enum Message: Equatable {
        case question(AreaKind)
        case cleaning([AreaKind])
        case eve([TrashKind], rare: Rare?)
        case pickup([TrashKind], isBagged: Bool, cleaning: [AreaKind], rare: Rare?)
    }

    /// 逃すと次が先になるごみと、その次の日
    struct Rare: Equatable {
        let kind: TrashKind
        let next: Date
    }

    struct Notice: Equatable {
        let date: Date
        /// どの収集日の知らせか。押したボタンを、その日の分として記録する
        var pickup: Date?
        let message: Message
        /// 予約の最後の1通
        var isLast = false
    }

    struct Request {
        /// 休み明けから数えた汚れ方で渡す
        var areas: [AreaSnapshot] = []
        var createdAt: Date
        var days: CleaningSchedule.Days = [:]
        /// 今日もう返事をした
        var isAnsweredToday = false
        /// 今日もう聞いた場所
        var askedToday: AreaKind?
        /// 今日の掃除の日のうち、返事を済ませた場所
        var handledToday: [AreaKind] = []
        /// 掃除の通知の時刻。切っていれば nil
        var cleaning: ClockTime?
        var bins: [TrashBin] = []
        var eve: ClockTime?
        var pickup: ClockTime?
        /// 家を空ける期間。何も送らない
        var aways: [OffPeriod] = []
        /// ごみの収集がない期間
        var closures: [OffPeriod] = []
    }

    static func make(_ request: Request, now: Date, calendar: Calendar) -> [Notice] {
        let today = calendar.startOfDay(for: now), pickups = PickupCalendar(off: request.closures + request.aways, calendar: calendar)
        var notices: [Notice] = []
        var questions = 0

        /// 過ぎた時刻と、休みの間は送らない
        func date(_ time: ClockTime?, on day: Date) -> Date? {
            time.map { $0.date(on: day, calendar: calendar) }.flatMap { $0 > now && !request.aways.contains($0) ? $0 : nil }
        }

        /// ごみの日の朝の1通は、もう送り終えた。「出してきた」を押して予約し直しても、その朝に2通目を送らない
        func isMorningOver(_ day: Date) -> Bool {
            guard let pickup = request.pickup, pickup.date(on: day, calendar: calendar) <= now else { return false }
            return request.bins.contains { pickups.isPickup($0, on: day) }
        }

        for offset in 0..<horizon {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let tomorrow = calendar.date(byAdding: .day, value: 1, to: day) else { continue }
            let handled = offset == 0 ? request.handledToday : []

            // 朝
            var cleaning: [AreaKind] = []
            if request.cleaning != nil {
                // すでに済ませた場所を外すのは、いまの記録で分かる今日と明日だけ
                cleaning = offset < 2
                    ? CleaningSchedule.due(request.areas, on: day, days: request.days, calendar: calendar).filter { !handled.contains($0) }
                    : request.areas.map(\.kind).filter { CleaningSchedule.isScheduled($0, on: day, days: request.days, calendar: calendar) }
            }
            let bins = request.pickup == nil ? [] : due(request.bins, on: day, pickups)
            if !bins.isEmpty {
                if let date = date(request.pickup, on: day) {
                    notices.append(Notice(date: date, pickup: day, message: .pickup(
                        bins.map(\.kind), isBagged: bins.allSatisfy { pickups.isBagged($0, for: day) }, cleaning: cleaning, rare: rare(bins, after: day, pickups)
                    )))
                }
            } else if !isMorningOver(day), let date = date(request.cleaning, on: day) {
                if !cleaning.isEmpty {
                    notices.append(Notice(date: date, message: .cleaning(cleaning)))
                } else if questions < Tuning.notificationDays, offset > 0 || !request.isAnsweredToday,
                          let kind = CleaningSchedule.question(request.areas, on: day, days: request.days, handled: handled, asked: offset == 0 ? request.askedToday : nil, calendar: calendar),
                          let area = request.areas.first(where: { $0.kind == kind }), Upkeep.shouldAsk(area, createdAt: request.createdAt, at: date) {
                    // 掃除の日が決まっていない日は、1か所だけ聞く。使わない人に送り続けないよう3通だけ
                    questions += 1
                    notices.append(Notice(date: date, message: .question(kind)))
                }
            }

            // 前の夜。もうまとめてあれば知らせない
            if let date = date(request.eve, on: day) {
                let bins = due(request.bins, on: tomorrow, pickups).filter { !pickups.isBagged($0, for: tomorrow) }
                if !bins.isEmpty {
                    notices.append(Notice(date: date, pickup: tomorrow, message: .eve(bins.map(\.kind), rare: rare(bins, after: tomorrow, pickups))))
                }
            }
        }
        notices.sort { $0.date < $1.date }
        // 曜日で続く通知があるときだけ、そこで止まることを伝える
        if let last = notices.last, last.date.timeIntervalSince(now) > Double(horizon - 9) * 86_400 { notices[notices.count - 1].isLast = true }
        return notices
    }

    private static func due(_ bins: [TrashBin], on day: Date, _ pickups: PickupCalendar) -> [TrashBin] {
        bins.filter { pickups.isPickup($0, on: day) && !pickups.isAnswered($0, for: day) }
    }

    static func rare(_ bins: [TrashBin], after day: Date, _ pickups: PickupCalendar) -> Rare? {
        bins.compactMap { bin in pickups.next(bin, after: day).map { Rare(kind: bin.kind, next: $0) } }
            .filter { $0.next.timeIntervalSince(day) >= Double(rareAfter) * 86_400 }
            .max { $0.next < $1.next }
    }
}
