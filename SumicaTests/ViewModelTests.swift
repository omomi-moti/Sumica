import Foundation
import Testing
@testable import Sumica

/// カードの出し分けと、押したあとに残る記録。3D は作るだけで動かさない
struct ViewModelTests {
    let hand = Hand()
    let settings = SettingsStore(defaults: emptyDefaults())
    let stage = RoomStage(layout: .initial)

    private func room(_ record: RoomRecord) throws -> (RoomStore, RoomViewModel) {
        let clock = hand.clock, store = try RoomStore(repository: InMemoryRoomRepository(record), settings: settings, clock: clock)
        let garage = try GarageStore(repository: InMemoryGarageRepository(), settings: settings, clock: clock)
        let notifications = NotificationService(room: store, garage: garage, settings: settings, clock: clock)
        return (store, RoomViewModel(room: store, garage: garage, settings: settings, notifications: notifications, clock: clock, stage: stage))
    }

    // MARK: - 部屋のカード

    @Test func 日付が変わったら昨日の案を今日の問いに戻す() throws {
        let (store, model) = try room(SumicaTests.room())
        model.answerNotTidy()
        guard case .suggestion = model.card else { Issue.record("案が出ない"); return }
        model.refresh()
        guard case .suggestion = model.card else { Issue.record("同じ日なのに案が消えた"); return }
        hand.now = at(1, 7)
        model.refresh()
        #expect(model.card == .question(try #require(store.questionArea)))
    }

    @Test func 予定をやめてもほかの問いは残り元に戻せる() throws {
        var record = SumicaTests.room([.desk, .floor])
        record.cleaningDays = [.desk: [4], .floor: [4]]
        let (store, model) = try room(record), first = try #require(store.questionArea)
        store.markAnswered(first, promise: CleaningPromise(kind: first, cue: .lunch, date: at(0, 12.75)))
        hand.now = at(0, 13)
        model.refresh()
        guard case .promise(let promise) = model.card else { Issue.record("予定のカードが出ない"); return }
        model.cancelPromise(promise)
        #expect(!store.isAnsweredToday)
        #expect(store.todaysPromises.isEmpty)
        model.undo()
        #expect(store.todaysPromises == [promise])
    }

    @Test func 休んでいる間は休みのカードだけを出す() throws {
        let (_, model) = try room(SumicaTests.room())
        settings.startAway(until: at(3), now: noon)
        model.refresh()
        #expect(model.card == .away(until: at(3)))
        model.endAway()
        guard case .question = model.card else { Issue.record("問いに戻らない"); return }
    }
}
