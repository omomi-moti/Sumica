import Foundation
import Testing
@testable import Sumica

/// `noon` は水曜。曜日の番号は 1 が日曜で、水曜は 4
struct GaragePickupTests {
    let hand = Hand()

    private func store(_ weekdays: Set<Int>, _ edit: (inout TrashBin) -> Void = { _ in }, closures: [OffPeriod] = [], settings: SettingsStore? = nil) throws -> GarageStore {
        var bin = TrashBin(.burnable, now: at(-20))
        bin.weekdays = weekdays
        edit(&bin)
        return try GarageStore(
            repository: InMemoryGarageRepository(GarageRecord(bins: [bin], closures: closures)),
            settings: settings ?? SettingsStore(defaults: emptyDefaults()), clock: hand.clock
        )
    }

    // MARK: - 押し忘れ

    @Test func 答えずに日付が変わったら次の日に聞く() throws {
        let store = try store([4])
        hand.now = at(1, 9)
        #expect(store.missed?.kinds == [.burnable])
        #expect(store.missed?.date == at(0))
        store.takeOut([.burnable], for: at(0))
        #expect(store.missed == nil)
        // 押したときではなく、収集日の朝に出したとみなす
        #expect(store.bin(.burnable)?.takenOutAt == at(0, 8))
    }

    @Test func 押し忘れた次の回はまとめてある扱いにしない() throws {
        let store = try store([4, 7])
        hand.now = at(-1, 20)
        store.bag([.burnable])
        #expect(store.isBagged(.burnable))
        // 土曜の前の夜。水曜の分は、出したか答えていない
        hand.now = at(2, 20)
        #expect(!store.isBagged(.burnable))
        #expect(store.dueTomorrow == [.burnable])
        store.bag([.burnable])
        #expect(store.bin(.burnable)?.baggedAt == at(2, 20))
        // 次の回をまとめたあとに水曜の分へ答えても、いまの袋は消えない
        store.takeOut([.burnable], for: at(0))
        #expect(store.isBagged(.burnable))
    }

    @Test func 次の収集日が来たら前の回はもう聞かない() throws {
        let store = try store([4, 7])
        hand.now = at(3, 7)
        #expect(store.missed == nil)
        #expect(store.dueToday == [.burnable])
    }

    @Test func 四日たったらもう聞かない() throws {
        let store = try store([4])
        hand.now = at(3, 9)
        #expect(store.missed != nil)
        hand.now = at(4, 9)
        #expect(store.missed == nil)
    }

    @Test func ごみの日を決める前の回は聞かない() throws {
        let store = try store([])
        store.toggleWeekday(3, for: .burnable)
        #expect(store.missed == nil)
        // 決めた時刻の記録がなければ、答えていない分を聞く
        #expect(try self.store([3]).missed?.date == at(-1))
    }

    @Test func 出していないと答えた袋は次の回に出す() throws {
        let store = try store([4, 7])
        hand.now = at(-1, 20)
        store.bag([.burnable])
        hand.now = at(1, 9)
        store.skip([.burnable], for: at(0))
        #expect(store.missed == nil)
        hand.now = at(2, 20)
        #expect(store.isBagged(.burnable))
    }

    // MARK: - どの収集日への返事か

    @Test func 二日続く収集日は夕方に押しても翌日の分を済みにしない() throws {
        let store = try store([4, 5])
        hand.now = at(0, 18)
        store.takeOut([.burnable])
        #expect(store.dueToday.isEmpty)
        #expect(store.dueTomorrow == [.burnable])
    }

    @Test func 前の夜に出したら翌日の分が済みになる() throws {
        let store = try store([5])
        hand.now = at(0, 21)
        store.takeOut([.burnable])
        hand.now = at(1, 7)
        #expect(store.dueToday.isEmpty)
        #expect(store.missed == nil)
    }

    @Test func 収集日と関係なく出しても次の回は聞く() throws {
        let store = try store([7])
        hand.now = at(0, 21)
        store.takeOut([.burnable])
        hand.now = at(3, 7)
        #expect(store.dueToday == [.burnable])
    }

    // MARK: - 収集がない期間と、家を空ける期間

    @Test func 収集がない期間はごみの日にならず次の日付もとばす() throws {
        let store = try store([5], closures: [OffPeriod(from: at(1), until: at(2))])
        #expect(store.dueTomorrow.isEmpty)
        #expect(store.pickups(on: at(1)).isEmpty)
        #expect(store.next(.burnable, after: noon) == at(8))
        hand.now = at(2, 9)
        #expect(store.missed == nil)
    }

    @Test func 家を空けている間はごみが溜まらず留守中の分も聞かない() throws {
        let settings = SettingsStore(defaults: emptyDefaults()), store = try store([5], settings: settings)
        let before = store.fill(.burnable)
        settings.startAway(until: at(3), now: noon)
        hand.now = at(2)
        #expect(abs(store.fill(.burnable) - before) < 0.0001)
        hand.now = at(4, 12)
        #expect(store.missed == nil)
        #expect(abs(store.fill(.burnable) - before - 1.5 / 4) < 0.0001)
    }
}
