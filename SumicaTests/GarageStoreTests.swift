import Foundation
import Testing
@testable import Sumica

struct GarageStoreTests {
    @Test func はじめて使うときは燃えるごみだけを置いて保存する() throws {
        let repository = InMemoryGarageRepository()
        let store = try GarageStore(repository: repository, settings: SettingsStore(defaults: emptyDefaults()), clock: stillClock())
        #expect(store.bins.map(\.kind) == [.burnable])
        #expect(repository.saved == store.record)
    }

    @Test func 進めた先で出したごみは今に持ち帰らずごみの日は残す() throws {
        let clock = stillClock(), repository = InMemoryGarageRepository()
        let store = try GarageStore(repository: repository, settings: SettingsStore(defaults: emptyDefaults()), clock: clock)
        let before = try #require(store.bin(.burnable))
        clock.travel(to: 2 * day)
        store.takeOut([.burnable])
        store.toggleWeekday(3, for: .burnable)
        #expect(store.bin(.burnable)?.takenOutAt == noon.addingTimeInterval(2 * day))
        #expect(repository.saved?.bins.first?.takenOutAt == nil)

        clock.returnToNow()
        var expected = before
        expected.weekdays = [3]
        expected.scheduledAt = noon
        #expect(store.bins == [expected])
        #expect(repository.saved == store.record)
    }

    // MARK: - 項目が足りないとき・読めないとき

    /// 必ず要る項目だけの記録
    private let sparse = #"{"bins":[{"kind":"plastic","weekdays":[4],"emptiedAt":0}],"isEveOn":true}"#

    @Test func 項目の足りない記録も残りを既定値で読む() throws {
        let defaults = emptyDefaults()
        defaults.set(Data(sparse.utf8), forKey: "garage")
        let store = try GarageStore(repository: UserDefaultsGarageRepository(defaults: defaults), settings: SettingsStore(defaults: emptyDefaults()), clock: stillClock())
        let bin = try #require(store.bin(.plastic))
        #expect(bin.weekdays == [4])
        #expect(bin.weeks.isEmpty)
        #expect(bin.fullDays == TrashKind.plastic.typicalFullDays)
        #expect(store.record.isEveOn)
        #expect(store.record.deadline == ClockTime(hour: 8))
        #expect(!store.record.hasChosenNotification)
    }

    @Test func 読めない記録は初期値で上書きしない() {
        let defaults = emptyDefaults(), broken = Data("{".utf8)
        defaults.set(broken, forKey: "garage")
        #expect(throws: (any Error).self) {
            try GarageStore(repository: UserDefaultsGarageRepository(defaults: defaults), settings: SettingsStore(defaults: emptyDefaults()), clock: stillClock())
        }
        #expect(defaults.data(forKey: "garage") == broken)
    }
}
