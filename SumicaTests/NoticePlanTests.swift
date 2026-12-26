import Foundation
import Testing
@testable import Sumica

struct NoticePlanTests {
    /// 8:00 の通知より前。`noon` は水曜
    let morning = at(0, 7.5)

    private func areas(_ ages: [(AreaKind, Double)]) -> [AreaSnapshot] {
        ages.map { AreaSnapshot(id: UUID(), kind: $0, lastVerifiedCleanAt: morning.addingTimeInterval(-$1 * day), halfLife: Tuning.halfLife(for: $0)) }
    }

    private func request(_ areas: [AreaSnapshot], _ edit: (inout NoticePlan.Request) -> Void = { _ in }) -> NoticePlan.Request {
        var request = NoticePlan.Request(areas: areas, createdAt: at(-30), cleaning: ClockTime(hour: 8))
        edit(&request)
        return request
    }

    private func plan(_ request: NoticePlan.Request, now: Date? = nil) -> [NoticePlan.Notice] { NoticePlan.make(request, now: now ?? morning, calendar: .current) }

    private func bin(_ weekdays: Set<Int>, _ edit: (inout TrashBin) -> Void = { _ in }) -> TrashBin {
        var bin = TrashBin(.burnable, now: at(-20))
        bin.weekdays = weekdays
        edit(&bin)
        return bin
    }

    // MARK: - 掃除

    @Test func 今日の分に答えたら今日の通知は送らない() {
        let areas = areas([(.desk, 10), (.floor, 20)])
        #expect(plan(request(areas)).first?.date == at(0, 8))
        #expect(plan(request(areas) { $0.isAnsweredToday = true }).first?.date == at(1, 8))
    }

    @Test func 掃除の日に答えた場所は今日の通知から外す() {
        let areas = areas([(.desk, 10), (.floor, 20)]), days: CleaningSchedule.Days = [.desk: [4], .floor: [4]]
        #expect(plan(request(areas) { $0.days = days; $0.handledToday = [.floor] }).first?.message == .cleaning([.desk]))
        let done = plan(request(areas) { $0.days = days; $0.handledToday = [.floor, .desk]; $0.isAnsweredToday = true })
        // できなかった場所は、次の日に回して聞く
        #expect(done.first?.date == at(1, 8))
    }

    /// 火曜が床の掃除の日で、できないまま水曜になった
    @Test func 通知と画面は同じ場所を聞く() throws {
        let areas = areas([(.desk, 10), (.floor, 5)]), days: CleaningSchedule.Days = [.floor: [3]]
        let screen = CleaningSchedule.question(areas, on: at(0), days: days, calendar: .current)
        #expect(screen == .floor)
        #expect(plan(request(areas) { $0.days = days }).first?.message == .question(.floor))
    }

    @Test func 全部を掃除したばかりでも汚れるころに3通は届く() {
        let notices = plan(request(areas([(.floor, 0), (.bed, 0), (.bath, 0)])))
        #expect(notices.count == Tuning.notificationDays)
        #expect(notices.allSatisfy { $0.date > at(3) })
    }

    // MARK: - ごみ

    @Test func 押し忘れた古い袋があっても次の前の夜は知らせる() {
        let bin = bin([5]) { ($0.baggedAt, $0.baggedFor) = (at(-7, 20), at(-6)) }
        let notices = plan(request([]) { $0.cleaning = nil; $0.bins = [bin]; $0.eve = ClockTime(hour: 20) })
        #expect(notices.first?.date == at(0, 20))
        #expect(notices.first?.pickup == at(1))
    }

    @Test func 収集がない期間の通知は送らない() {
        let closures = [OffPeriod(from: at(8), until: at(12))]
        let notices = plan(request([]) {
            $0.cleaning = nil
            $0.bins = [bin([5])]
            ($0.eve, $0.pickup, $0.closures) = (ClockTime(hour: 20), ClockTime(hour: 7), closures)
        })
        #expect(notices.compactMap(\.pickup).contains(at(1)))
        #expect(!notices.compactMap(\.pickup).contains(at(8)))
        #expect(notices.compactMap(\.pickup).contains(at(15)))
    }

    /// 水曜の朝。7:00 のごみの通知に、机の掃除もまとめてある
    @Test(arguments: [false, true]) func ごみの通知が届いた朝は2通目を送らない(isTakenOut: Bool) {
        for days: CleaningSchedule.Days in [[.desk: [4]], [:]] {
            let request = request(areas([(.desk, 10)])) {
                $0.days = days
                $0.bins = [bin([4]) { $0.answeredFor = isTakenOut ? at(0) : nil }]
                $0.pickup = ClockTime(hour: 7)
            }
            #expect(plan(request, now: at(0, 7.5)).first?.date == at(1, 8))
        }
    }

    @Test func ごみの日でなければ朝の途中でも掃除を知らせる() {
        let request = request(areas([(.desk, 10)])) {
            $0.bins = [bin([5])]
            $0.pickup = ClockTime(hour: 7)
        }
        #expect(plan(request, now: at(0, 7.5)).first?.message == .question(.desk))
    }

    // MARK: - 休み

    @Test func 休んでいる間は掃除もごみも送らない() {
        let away = OffPeriod(from: at(0, 7), until: at(5))
        let notices = plan(request(areas([(.desk, 10)])) {
            $0.bins = [bin([1, 2, 3, 4, 5, 6, 7])]
            ($0.eve, $0.pickup, $0.aways) = (ClockTime(hour: 20), ClockTime(hour: 7), [away])
        })
        #expect(notices.first?.date == at(5, 7))
    }

    @Test func どんな記録でも過ぎた時刻や1日3通以上は予約しない() {
        var random = SeededRandom("notices")
        for _ in 0..<400 {
            func pick(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &random) }
            let now = at(pick(0...6), Double(pick(0...23)))
            let days = Dictionary(uniqueKeysWithValues: AreaKind.allCases.map { ($0, Set((0..<pick(0...3)).map { _ in pick(1...7) })) })
            let away = OffPeriod(from: now, until: now.addingTimeInterval(Double(pick(0...10)) * day))
            let notices = plan(request(areas(AreaKind.allCases.map { ($0, Double(pick(0...12))) })) {
                $0.days = days
                $0.bins = [bin([pick(1...7), pick(1...7)])]
                ($0.eve, $0.pickup, $0.aways) = (ClockTime(hour: 20), ClockTime(hour: 7), [away])
            }, now: now)
            #expect(notices.allSatisfy { $0.date > now && !away.contains($0.date) })
            #expect(notices.count <= 60)
            #expect(Dictionary(grouping: notices) { Calendar.current.startOfDay(for: $0.date) }.values.allSatisfy { $0.count <= 2 })
        }
    }
}
