import Foundation
import Testing
@testable import Sumica

/// ごみの日の計算。`noon` は12月の第4水曜。曜日の番号は 1 が日曜で、水曜は 4
struct PickupCalendarTests {
    private let pickups = PickupCalendar(calendar: .current)

    private func bin(_ weekdays: Set<Int>, _ edit: (inout TrashBin) -> Void = { _ in }) -> TrashBin {
        var bin = TrashBin(.burnable, now: at(-20))
        bin.weekdays = weekdays
        edit(&bin)
        return bin
    }

    // MARK: - ごみの日

    @Test func 毎週の収集は第5週も数える() {
        #expect(pickups.next(bin([4]), after: noon) == at(7))
    }

    @Test func 第何週かを決めた収集は第5週を数えない() {
        // 12月30日は第5水曜。次の第1水曜は1月6日
        #expect(pickups.next(bin([4]) { $0.weeks = [1, 3] }, after: noon) == at(14))
    }

    @Test func 収集がない期間はとばす() {
        let closed = PickupCalendar(off: [OffPeriod(from: at(5), until: at(10))], calendar: .current)
        #expect(!closed.isPickup(bin([4]), on: at(7)))
        #expect(closed.next(bin([4]), after: noon) == at(14))
    }

    @Test func 今日と前の日とそれ以外を分ける() {
        #expect(pickups.phase(bin([]), now: noon) == .unset)
        #expect(pickups.phase(bin([4]), now: noon) == .today)
        #expect(pickups.phase(bin([5]), now: noon) == .eve)
        #expect(pickups.phase(bin([7]), now: noon) == .quiet(next: at(3)))
    }

    @Test func 返事をした分はとばして次の収集日を見る() {
        #expect(pickups.phase(bin([4]) { $0.answeredFor = at(0) }, now: noon) == .quiet(next: at(7)))
        #expect(pickups.phase(bin([5]) { $0.answeredFor = at(1) }, now: noon) == .quiet(next: at(8)))
    }

    // MARK: - 押し忘れ

    @Test func 押し忘れは3日後まで聞く() {
        let bin = bin([4])
        #expect(pickups.missed(bin, now: at(1, 9)) == at(0))
        #expect(pickups.missed(bin, now: at(3, 9)) == at(0))
        #expect(pickups.missed(bin, now: at(4, 9)) == nil)
    }

    @Test func 返事をした分やごみの日を決める前の分は聞かない() {
        #expect(pickups.missed(bin([4]) { $0.answeredFor = at(0) }, now: at(1, 9)) == nil)
        #expect(pickups.missed(bin([4]) { $0.scheduledAt = at(0, 12) }, now: at(1, 9)) == nil)
    }

    // MARK: - どの収集日の分か

    @Test func 押し忘れた分があれば出したのはその分とみなす() {
        // 火曜が収集日で、答えないまま水曜になった
        #expect(pickups.target(bin([3]), now: noon) == at(-1))
        // これからまとめる袋は、次の火曜に出す
        #expect(pickups.upcoming(bin([3]), now: noon) == at(6))
    }

    @Test func 二日続く収集日は返事をしたら翌日の分に移る() {
        let bin = bin([4, 5])
        #expect(pickups.target(bin, now: noon) == at(0))
        var answered = bin
        answered.answeredFor = at(0)
        #expect(pickups.target(answered, now: noon) == at(1))
        #expect(pickups.upcoming(answered, now: noon) == at(1))
    }

    // MARK: - 溜まり具合

    @Test func 日数に比例して溜まりいっぱいを超えるとあふれる() {
        let bin = bin([]) { ($0.emptiedAt, $0.fullDays) = (at(0), 4) }
        #expect(PickupCalendar.fill(bin, aways: [], now: at(2)) == 0.5)
        #expect(PickupCalendar.fill(bin, aways: [], now: at(8)) == 2)
    }

    @Test func 家を空けている間は溜まらない() {
        let bin = bin([]) { ($0.emptiedAt, $0.fullDays) = (at(0), 4) }
        #expect(PickupCalendar.fill(bin, aways: [OffPeriod(from: at(1), until: at(3))], now: at(4)) == 0.5)
    }

    @Test func 袋にまとめたらそこから溜まり直す() {
        let bin = bin([]) { ($0.emptiedAt, $0.baggedAt, $0.fullDays) = (at(0), at(4), 4) }
        #expect(PickupCalendar.fill(bin, aways: [], now: at(5)) == 0.25)
    }

    // MARK: - 記録

    @Test func 必ず要る項目だけの記録も残りを既定値で読む() throws {
        let bin = try JSONDecoder().decode(TrashBin.self, from: Data(#"{"kind":"plastic","emptiedAt":0}"#.utf8))
        #expect(bin.weekdays.isEmpty && bin.weeks.isEmpty)
        #expect(bin.fullDays == TrashKind.plastic.typicalFullDays)
        #expect(bin.answeredFor == nil)
    }
}
