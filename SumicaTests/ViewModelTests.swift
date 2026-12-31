import Foundation
import Testing
@testable import Sumica

/// カードの出し分けと、押したあとに残る記録。3D は作るだけで動かさない
struct ViewModelTests {
    let hand = Hand()
    let settings = SettingsStore(defaults: emptyDefaults())
    let stage = RoomStage(layout: .initial)

    private func garage(_ weekdays: [TrashKind: Set<Int>]) throws -> (GarageStore, GarageViewModel) {
        var record = GarageRecord(bins: TrashKind.allCases.filter { weekdays[$0] != nil }.map { TrashBin($0, now: at(-20)) }, hasChosenNotification: true)
        for i in record.bins.indices { record.bins[i].weekdays = weekdays[record.bins[i].kind] ?? [] }
        let clock = hand.clock, store = try GarageStore(repository: InMemoryGarageRepository(record), settings: settings, clock: clock)
        return (store, GarageViewModel(garage: store, settings: settings, notifications: try notifications(store, clock), clock: clock, stage: stage))
    }

    private func notifications(_ garage: GarageStore, _ clock: AppClock) throws -> NotificationService {
        NotificationService(room: try RoomStore(repository: InMemoryRoomRepository(), settings: settings, clock: clock), garage: garage, settings: settings, clock: clock)
    }

    private func room(_ record: RoomRecord) throws -> (RoomStore, RoomViewModel) {
        let clock = hand.clock, store = try RoomStore(repository: InMemoryRoomRepository(record), settings: settings, clock: clock)
        let garage = try GarageStore(repository: InMemoryGarageRepository(), settings: settings, clock: clock)
        let notifications = NotificationService(room: store, garage: garage, settings: settings, clock: clock)
        return (store, RoomViewModel(room: store, garage: garage, settings: settings, notifications: notifications, clock: clock, stage: stage))
    }

    // MARK: - ごみの通知のボタン

    @Test func 古い通知のボタンはその通知の分だけを記録する() throws {
        let (store, model) = try garage([.burnable: [2], .plastic: [4]])
        let old = try #require(TrashTarget(NoticePlan.Notice(date: at(-2, 7), pickup: at(-2), message: .pickup([.burnable], isBagged: false, cleaning: [], rare: nil))))
        model.perform(.takenOut, old, isShown: false)
        #expect(store.bin(.burnable)?.answeredFor == at(-2))
        #expect(store.bin(.plastic)?.takenOutAt == nil)
        #expect(store.dueToday == [.plastic])
        // 過ぎた分を、いまからまとめた扱いにはしない
        model.perform(.bagged, old, isShown: false)
        #expect(store.bin(.burnable)?.baggedAt == nil)
    }

    @Test func 置き場が無いうちに出しても収集車のカードで止まらない() throws {
        let (store, model) = try garage([.burnable: [4]])
        stage.onCollected = { model.didCollect() }
        model.takeOut([.burnable])
        #expect(store.dueToday.isEmpty)
        guard case .message(_, _, canUndo: true) = model.card else { Issue.record("カードが \(model.card) のまま"); return }
    }

    @Test func 押し忘れた分は次の日のカードで聞く() throws {
        let (_, model) = try garage([.burnable: [3]])
        model.showBase()
        #expect(model.card == .missed([.burnable], at(-1)))
    }

    @Test func ごみの日を決めたら一度だけ通知を入れるか聞く() async throws {
        let (store, model) = try garage([.burnable: [7]])
        store.update { $0.hasChosenNotification = false }
        model.showBase()
        #expect(model.card == .askNotice)
        model.chooseNotice(false)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.card == .quiet)
        #expect(!store.record.isEveOn)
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

    // MARK: - 猫と遊ぶ

    @Test func 猫と遊んでも何も記録しない() throws {
        let (store, model) = try room(SumicaTests.room())
        let before = store.record, base = model.card
        model.meetCat()
        #expect(model.card == .cat(isPlaying: false) && model.isFocused && model.focusedKind == nil)
        #expect(stage.shot == .cat)
        model.takeOutWand()
        #expect(model.isPlaying && stage.shot == .play)
        // 遊んでいる間にもう一度猫に触れても、猫じゃらしは出たまま
        model.meetCat()
        #expect(model.isPlaying)
        let aim = stage.wand.aim
        #expect(stage.model.bounds.contains(aim.x, aim.z) && aim.y > stage.model.top(aim.x, aim.z))
        model.putWandAway()
        #expect(model.isWithCat && !model.isPlaying && stage.shot == .cat)
        model.leaveFocus()
        #expect(model.card == base && stage.shot == .overview)
        #expect(store.record == before)
    }

    // MARK: - 模様替え

    private func remodel() throws -> (RoomStore, RemodelViewModel) {
        let store = try RoomStore(repository: InMemoryRoomRepository(SumicaTests.room()), settings: settings, clock: hand.clock)
        let model = RemodelViewModel(room: store, settings: settings, stage: stage)
        model.begin()
        return (store, model)
    }

    @Test func 家具と間取りを続けて変えても最初まで戻せる() throws {
        let (_, model) = try remodel(), start = model.layout
        model.add(.sofa)
        model.setTool(.zones)
        model.apply(.wide)
        model.swapZones(.desk, .floor)
        while model.canUndo { model.undo() }
        #expect(model.layout == start)
    }

    @Test func 完了して開き直しても前の間取りに戻せる() throws {
        let (store, model) = try remodel(), start = model.layout
        model.add(.sofa)
        model.apply(.wide)
        model.save()
        model.end()
        model.begin()
        #expect(model.canUndo)
        while model.canUndo { model.undo() }
        model.save()
        #expect(store.layout == start)
    }

    @Test func 途中で打ち切られた操作も元に戻せる() throws {
        let (_, model) = try remodel(), start = model.layout
        model.resizeRoom(width: 5, depth: 6)
        #expect(model.draft != nil)
        model.undo()
        #expect(model.draft == nil)
        #expect(model.layout == start)
    }

    @Test func 最初からやり直したら前の部屋には戻れない() throws {
        let (store, model) = try remodel()
        model.apply(.wide)
        model.save()
        model.end()
        store.reset()
        model.reset()
        #expect(!model.canUndo)
    }

    // MARK: - はじめて使うとき

    @Test func 断ったら前に入れていた朝の通知も切る() async throws {
        settings.isNotificationOn = true
        let clock = hand.clock, store = try RoomStore(repository: InMemoryRoomRepository(), settings: settings, clock: clock)
        let garage = try GarageStore(repository: InMemoryGarageRepository(), settings: settings, clock: clock)
        let model = OnboardingViewModel(room: store, settings: settings, notifications: NotificationService(room: store, garage: garage, settings: settings, clock: clock), stage: stage)
        model.finish(wantsNotification: false)
        try await Task.sleep(for: .milliseconds(50))
        #expect(!settings.isNotificationOn)
    }
}
