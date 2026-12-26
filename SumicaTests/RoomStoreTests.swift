import Foundation
import Testing
@testable import Sumica

struct RoomStoreTests {
    let clock = stillClock()

    private func store(_ repository: InMemoryRoomRepository) throws -> RoomStore {
        try RoomStore(repository: repository, settings: SettingsStore(defaults: emptyDefaults()), clock: clock)
    }

    // MARK: - 間取りと区画

    @Test func 間取りから区画をなくすと記録と曜日も一度に消える() throws {
        let repository = InMemoryRoomRepository(room()), store = try store(repository)
        store.setCleaningDays([2], for: .bath)
        let count = repository.saveCount
        var layout = store.layout
        layout.zones.removeAll { $0.kind == .bath }
        store.apply(layout)

        let saved = try #require(repository.saved)
        #expect(repository.saveCount == count + 1)
        #expect(saved.layout == layout)
        #expect(saved.areas.map(\.kind) == AreaKind.allCases.filter { $0 != .bath })
        #expect(saved.cleaningDays.isEmpty)
    }

    @Test func 足した区画はいま綺麗な状態から始まりほかの記録は変わらない() throws {
        var before = room()
        before.areas.removeAll { $0.kind == .bath }
        before.layout.zones.removeAll { $0.kind == .bath }
        let store = try store(InMemoryRoomRepository(before))
        store.apply(.initial)

        #expect(store.areas.map(\.kind) == AreaKind.allCases)
        #expect(store.area(.bath)?.lastVerifiedCleanAt == noon)
        #expect(store.area(.desk)?.lastVerifiedCleanAt == noon.addingTimeInterval(-5 * day))
    }

    @Test func 最初に選ばなかった区画は家具を動かしても増えない() throws {
        let store = try store(InMemoryRoomRepository(room([.desk, .bed])))
        var layout = store.layout
        layout.items.removeLast()
        store.apply(layout)
        #expect(store.areas.map(\.kind) == [.desk, .bed])
    }

    @Test func 記録していた区画がすべてなくなったら残った区画を記録する() throws {
        let store = try store(InMemoryRoomRepository(room([.desk])))
        var layout = store.layout
        layout.zones.removeAll { $0.kind == .desk }
        store.apply(layout)
        #expect(store.areas.map(\.kind) == AreaKind.allCases.filter { $0 != .desk })
    }

    // MARK: - 今日の問い

    @Test func 聞かれた場所を掃除してもその日の問いは変わらない() throws {
        let store = try store(InMemoryRoomRepository(room()))
        let question = try #require(store.questionArea)
        store.markClean(question, isConfirmation: false)
        #expect(store.questionArea == question)
        #expect(store.isAnsweredToday)
        #expect(store.record?.areas.first { $0.kind == question }?.cleanedCount == 1)
    }

    // MARK: - 時間を進める

    @Test func 進めた先での掃除は今に持ち帰らず曜日は残す() throws {
        let repository = InMemoryRoomRepository(room()), store = try store(repository)
        let before = try #require(store.record)
        clock.travel(to: 3 * day)
        store.markClean(.desk, isConfirmation: false)
        store.setCleaningDays([2, 5], for: .bed)
        #expect(store.area(.desk)?.lastVerifiedCleanAt == noon.addingTimeInterval(3 * day))
        // 進めたままアプリが終わっても、未来の記録は端末に残らない
        #expect(repository.saved?.areas == before.areas)
        #expect(repository.saved?.days == before.days)

        clock.returnToNow()
        #expect(store.record?.areas == before.areas)
        #expect(store.cleaningDays == [.bed: [2, 5]])
        #expect(repository.saved == store.record)
    }

    @Test func 未来の日時が残った記録は今にそろえて読む() throws {
        var old = room(cleanedAgo: -2 * day)
        old.days = [noon.addingTimeInterval(2 * day).dayKey: .init(kind: .desk, isAnswered: true)]
        old.promises = [CleaningPromise(kind: .desk, cue: .bath, date: noon.addingTimeInterval(2 * day))]
        let repository = InMemoryRoomRepository(old), store = try store(repository)
        #expect(store.areas.allSatisfy { $0.lastVerifiedCleanAt == noon })
        #expect(store.record?.days.isEmpty == true)
        #expect(store.record?.promises.isEmpty == true)
        #expect(repository.saved == store.record)
    }

    // MARK: - 保存の失敗

    @Test func 保存に失敗したら知らせてあとで全部書き直せる() throws {
        let repository = InMemoryRoomRepository(room()), store = try store(repository)
        var failures = 0
        store.onSaveFailed = { failures += 1 }
        repository.error = Broken()
        store.markClean(.desk, isConfirmation: false)
        store.setCleaningDays([1], for: .bed)
        #expect(failures == 2)
        #expect(repository.saved != store.record)

        repository.error = nil
        store.save()
        #expect(failures == 2)
        #expect(repository.saved == store.record)
        #expect(store.area(.desk)?.lastVerifiedCleanAt == noon)
    }

    @Test func 消すのに失敗してももう一度の保存で消える() throws {
        let repository = InMemoryRoomRepository(room()), store = try store(repository)
        repository.error = Broken()
        store.reset()
        #expect(repository.saved != nil)
        repository.error = nil
        store.save()
        #expect(repository.saved == nil)
        #expect(!store.hasRoom)
    }

    // MARK: - 返事と約束

    private func promise(_ kind: AreaKind, _ cue: CleaningPromise.Cue = .home) -> CleaningPromise {
        CleaningPromise(kind: kind, cue: cue, date: cue.time.date(on: noon, calendar: .current))
    }

    /// 水曜に床と机を掃除する
    private func cleaningDay() throws -> RoomStore {
        var record = room([.desk, .floor])
        record.cleaningDays = [.desk: [4], .floor: [4]]
        return try store(InMemoryRoomRepository(record))
    }

    @Test func 別の場所に答えてもあとでやるの約束は残る() throws {
        let store = try cleaningDay(), first = try #require(store.questionArea)
        store.markAnswered(first, promise: promise(first))
        let second = try #require(store.questionArea)
        #expect(second != first)
        store.markAnswered(second)
        #expect(store.todaysPromises.map(\.kind) == [first])
        #expect(store.isAnsweredToday)
    }

    @Test func 約束をやめてもまだ答えていない問いは残る() throws {
        let store = try cleaningDay(), first = try #require(store.questionArea)
        store.markAnswered(first, promise: promise(first))
        let second = store.questionArea
        store.cancelPromise(first)
        #expect(store.todaysPromises.isEmpty)
        #expect(store.questionArea == second)
        #expect(!store.isAnsweredToday)
    }

    @Test func 外した区画の約束は残さない() throws {
        let store = try store(InMemoryRoomRepository(room()))
        store.markAnswered(.toilet, promise: promise(.toilet))
        var layout = store.layout
        layout.zones.removeAll { $0.kind == .toilet }
        store.apply(layout)
        #expect(store.record?.promises.isEmpty == true)
    }

    // MARK: - 模様替えの途中

    @Test func 途中で保存しても外した区画を戻せば記録も曜日も戻る() throws {
        let store = try store(InMemoryRoomRepository(room()))
        store.setCleaningDays([2], for: .floor)
        let before = try #require(store.record)
        var layout = store.layout
        layout.zones.removeAll { $0.kind == .floor }
        store.apply(layout, over: before)
        #expect(store.area(.floor) == nil)
        store.apply(before.layout, over: before)
        #expect(store.record == before)
    }

    // MARK: - 記録を直す

    @Test func 片付いていると答えても最後に掃除した時刻は変わらない() throws {
        let store = try store(InMemoryRoomRepository(room())), before = store.cleanedAt(.desk)
        store.markClean(.desk, isConfirmation: true)
        #expect(store.dirtiness(of: .desk) == 0)
        // 古い記録には掃除した時刻がないので、綺麗だと確かめた時刻で代える
        #expect(before == noon.addingTimeInterval(-5 * day))
        store.markClean(.desk, isConfirmation: false)
        #expect(store.record?.areas.first { $0.kind == .desk }?.cleanedAt == noon)
    }

    @Test func もう汚れていると直すと汚れだけが進む() throws {
        let store = try store(InMemoryRoomRepository(room(cleanedAgo: 0)))
        store.markClean(.bed, isConfirmation: false)
        store.markDirty(.bed)
        #expect(store.dirtiness(of: .bed) > Tuning.dirtinessDisplayCap)
        #expect(store.cleanedAt(.bed) == noon)
        #expect(store.dirtiness(of: .desk) == 0)
    }

    @Test func 取り消すと区画も返事も約束も元に戻り曜日は残る() throws {
        let store = try store(InMemoryRoomRepository(room())), question = try #require(store.questionArea)
        let before = try #require(store.record)
        store.markAnswered(question, promise: promise(question))
        store.markClean(question, isConfirmation: false)
        store.setCleaningDays([2], for: .bath)
        store.restore(before)
        #expect(store.record?.areas == before.areas)
        #expect(store.record?.days == before.days)
        #expect(store.record?.promises.isEmpty == true)
        #expect(store.cleaningDays == [.bath: [2]])
        #expect(!store.isAnsweredToday)
    }

    // MARK: - 掃除の途中

    @Test(arguments: [(20 * 60.0, true), (3 * 3_600.0, false)])
    func 掃除の途中で終了しても続けられるのは3時間まで(_ elapsed: TimeInterval, _ isKept: Bool) throws {
        let repository = InMemoryRoomRepository(room()), hand = Hand()
        let session = CleaningSession(kind: .desk, startedAt: noon)
        try RoomStore(repository: repository, settings: SettingsStore(defaults: emptyDefaults()), clock: hand.clock).beginSession(session)
        hand.now += elapsed
        let reopened = try RoomStore(repository: repository, settings: SettingsStore(defaults: emptyDefaults()), clock: hand.clock)
        #expect(reopened.record?.session == (isKept ? session : nil))
        #expect(repository.saved == reopened.record)
        reopened.markClean(.desk, isConfirmation: false)
        #expect(repository.saved?.session == nil)
    }

    @Test func 何も進まないうちにやめても途中の印は消す() throws {
        let store = try store(InMemoryRoomRepository(room()))
        store.beginSession(CleaningSession(kind: .desk, startedAt: noon))
        store.markPartlyClean(.desk, ratio: 0)
        #expect(store.record?.session == nil)
        #expect(store.area(.desk)?.lastVerifiedCleanAt == noon.addingTimeInterval(-5 * day))
    }

    // MARK: - しばらく休む

    @Test func 休んでいる間は汚れず明けたら続きから汚れる() throws {
        let defaults = emptyDefaults(), settings = SettingsStore(defaults: defaults), hand = Hand()
        let store = try RoomStore(repository: InMemoryRoomRepository(room(cleanedAgo: day)), settings: settings, clock: hand.clock)
        let before = store.dirtiness(of: .bed)
        settings.startAway(until: at(5), now: noon)
        hand.now = at(4)
        #expect(abs(store.dirtiness(of: .bed) - before) < 0.0001)
        hand.now = at(5, 6)
        #expect(store.dirtiness(of: .bed) > before)
        // 6時間だけ進んでいる
        #expect(store.area(.bed)?.lastVerifiedCleanAt == at(5, 6).addingTimeInterval(-1.25 * day))
        // 直した汚れ具合も、休みをまたいでずれない
        store.markDirty(.bed)
        #expect(abs(store.dirtiness(of: .bed) - 0.75) < 0.0001)
        #expect(SettingsStore(defaults: defaults).aways == settings.aways)
    }

    @Test func 早めに休みを終えるとその時から汚れる() {
        let settings = SettingsStore(defaults: emptyDefaults())
        settings.startAway(until: at(5), now: noon)
        settings.startAway(until: at(8), now: at(1))
        #expect(settings.aways == [OffPeriod(from: noon, until: at(8))])
        settings.endAway(now: at(2))
        #expect(settings.away(at: at(2)) == nil)
        #expect(settings.aways == [OffPeriod(from: noon, until: at(2))])
    }
}
