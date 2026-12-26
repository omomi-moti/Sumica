import Foundation
import Testing
@testable import Sumica

/// 今日聞く場所の決め方。`at(0)` は水曜の 0:00。曜日の番号は 1 が日曜で、水曜は 4
struct CleaningScheduleTests {
    /// 最後に綺麗だったのが、水曜の 0:00 の何日前か
    private func areas(_ ages: [(AreaKind, Double)]) -> [AreaSnapshot] {
        ages.map { AreaSnapshot(id: UUID(), kind: $0, lastVerifiedCleanAt: at(0).addingTimeInterval(-$1 * day), halfLife: Tuning.halfLife(for: $0)) }
    }

    private func question(
        _ areas: [AreaSnapshot], on date: Date = at(0), _ days: CleaningSchedule.Days = [:], handled: [AreaKind] = [], asked: AreaKind? = nil
    ) -> AreaKind? {
        CleaningSchedule.question(areas, on: date, days: days, handled: handled, asked: asked, calendar: .current)
    }

    // MARK: - 曜日を決めていないとき

    @Test func いちばん汚れた場所を聞く() {
        #expect(question(areas([(.desk, 1), (.floor, 10), (.bed, 5)])) == .floor)
    }

    @Test func 日中に掃除しても問いは変えない() {
        #expect(question(areas([(.desk, -0.5), (.floor, 10)]), asked: .desk) == .desk)
    }

    // MARK: - 掃除の日

    @Test func 掃除の日は決めた場所を汚れている順に聞く() {
        let areas = areas([(.desk, 3), (.floor, 20), (.bed, 30)]), days: CleaningSchedule.Days = [.desk: [4], .floor: [4]]
        #expect(question(areas, days) == .floor)
        #expect(question(areas, days, handled: [.floor]) == .desk)
        // 決めた場所が済んだら、もっと汚れた場所があっても聞かない
        #expect(question(areas, days, handled: [.floor, .desk]) == nil)
    }

    @Test func 前の日に済ませた場所は聞かずに休みにする() {
        #expect(question(areas([(.desk, 0.5), (.floor, 20)]), [.desk: [4]]) == nil)
    }

    @Test func できなかった場所は3日後まで回す() {
        // 火曜が床の掃除の日
        let areas = areas([(.desk, 30), (.floor, 5)]), days: CleaningSchedule.Days = [.floor: [3]]
        #expect(question(areas, on: at(0), days) == .floor)
        #expect(question(areas, on: at(2), days) == .floor)
        #expect(question(areas, on: at(3), days) == .desk)
    }

    @Test func すべての場所に曜日があればほかの日は休む() {
        #expect(question(areas([(.desk, 30), (.floor, 30)]), [.desk: [5], .floor: [6]]) == nil)
    }
}
