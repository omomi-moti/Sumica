import Observation
import SwiftUI

/// ふだんの画面。今日の問いと、区画に寄ったときの操作
@Observable
final class RoomViewModel {
    /// 画面下のカード。部屋が伝えることは常に1つだけ
    enum Card: Equatable {
        case question(AreaKind)
        case suggestion(AreaKind, index: Int)
        case later(AreaKind)
        /// 約束した時刻が来た
        case promise(CleaningPromise)
        case message(String, canUndo: Bool)
        /// 家を空けている
        case away(until: Date)
        case resting
        case focus(AreaKind)
        /// 猫のそばにいる。猫じゃらしを出していれば `isPlaying`
        case cat(isPlaying: Bool)
    }

    private(set) var card: Card = .resting
    private(set) var isPlan = false

    @ObservationIgnored var onStartCleaning: (AreaKind) -> Void = { _ in }

    @ObservationIgnored private let room: RoomStore
    @ObservationIgnored private let garage: GarageStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private var cardTask: Task<Void, Never>?
    /// 「片付いている」と答えた流れで綺麗にしている
    @ObservationIgnored private var isConfirming = false
    /// カードを出した日。日付が変わったら、今日の問いに戻す
    @ObservationIgnored private var shownOn = 0
    /// 取り消せるよう、直前の記録を持っておく
    @ObservationIgnored private var before: RoomRecord?

    init(room: RoomStore, garage: GarageStore, settings: SettingsStore, notifications: NotificationService, clock: AppClock, stage: RoomStage) {
        self.room = room
        self.garage = garage
        self.settings = settings
        self.notifications = notifications
        self.clock = clock
        self.stage = stage
        card = baseCard
        shownOn = clock.now.dayKey
    }

    // MARK: - 表示

    var greeting: String { Copy.greeting(hour: clock.hour) }
    var headline: String {
        Copy.headline(hour: clock.hour, average: room.averageDirtiness, worst: room.worstArea, isAnswered: room.isAnsweredToday, isLeft: isLeftToday, promise: promise, isRestDay: room.isRestDay, isAway: away != nil)
    }
    /// 時間を進めたまま見ているとき、いつの部屋か
    var viewing: String? { clock.isTraveling ? Copy.viewing(clock.momentLabel) : nil }
    var areaKinds: [AreaKind] { room.areas.map(\.kind) }
    /// 時刻が来た約束を先に出す。まだなら、次に来るもの
    var promise: CleaningPromise? { duePromise ?? room.todaysPromises.first }
    private var duePromise: CleaningPromise? { room.todaysPromises.last { clock.now >= $0.date.addingTimeInterval(-15 * 60) } }
    private var away: OffPeriod? { settings.away(at: clock.now) }
    /// 今日聞いた場所を、汚れたまま残すことにした
    private var isLeftToday: Bool { room.today.map { room.dirtiness(of: $0.kind) > 0.3 } ?? false }
    /// 端末の設定で通知を断られていると、選んだ時刻に知らせられない
    var isNotificationDenied: Bool { notifications.isDenied }
    var cues: [CleaningPromise.Cue] { CleaningPromise.cues(after: clock.now, calendar: .current) }
    var wipeProgress: Double { Double(stage.hud.wipeProgress) }

    /// 区画か猫に寄っている
    var isFocused: Bool { focusedKind != nil || isWithCat }
    var isWithCat: Bool { if case .cat = card { true } else { false } }
    var isPlaying: Bool { card == .cat(isPlaying: true) }
    var focusedKind: AreaKind? { if case .focus(let kind) = card { kind } else { nil } }
    var pinnedKind: AreaKind? { if case .question(let kind) = card { kind } else { nil } }

    /// 画面ではまだ綺麗に見えている。実物が汚れているなら、直せるようにする
    func looksClean(_ kind: AreaKind) -> Bool { room.dirtiness(of: kind) < Tuning.notificationThreshold }
    func isDusty(_ kind: AreaKind) -> Bool { room.dirtiness(of: kind) > 0.06 }
    func lastCleaned(_ kind: AreaKind) -> String {
        room.cleanedAt(kind).map { Copy.elapsed(since: $0, now: clock.now) } ?? ""
    }

    func question(for kind: AreaKind) -> String {
        room.isQuestionScheduled ? Copy.scheduledQuestion(for: kind) : Copy.question(for: kind)
    }

    /// 最初の一歩の案。ごみの日の前の日は、出たごみがすぐ家から消えるので、捨てる案を先に出す
    func microTasks(for kind: AreaKind) -> [String] {
        (garage.dueTomorrow.contains(.burnable) ? [Copy.bagOneThing] : []) + Copy.microTasks(for: kind)
    }

    // MARK: - カードの切り替え

    private var baseCard: Card {
        if let away { return .away(until: away.until) }
        if let duePromise { return .promise(duePromise) }
        guard !room.isAnsweredToday, let kind = room.questionArea else { return .resting }
        return .question(kind)
    }

    private func show(_ next: Card, thenBaseAfter seconds: Double? = nil) {
        cardTask?.cancel()
        shownOn = clock.now.dayKey
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { card = next }
        guard let seconds else { return }
        cardTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { showBase() }
        }
    }

    func showBase() { show(baseCard) }
    func say(_ text: String, canUndo: Bool = false) { show(.message(text, canUndo: canUndo), thenBaseAfter: canUndo ? 6 : 2.8) }

    /// 前面に戻ったとき。日付が変わっていれば新しい問いを出す
    func refresh() {
        switch card {
        case .resting, .question, .promise, .away: if card != baseCard { showBase() }
        // 昨日の案に答えると、今日の問いに答えたことになってしまう
        case .suggestion, .later: if shownOn != clock.now.dayKey || away != nil { showBase() }
        case .message, .focus, .cat: break
        }
    }

    func returnToNow() {
        clock.returnToNow()
        stage.move(to: .overview)
        showBase()
    }

    // MARK: - 今日の問い

    func answerTidy() {
        guard case .question(let kind) = card, !stage.isBusy else { return }
        isConfirming = true
        leavePlan()
        stage.move(to: .focus(kind), over: 0.5)
        stage.sweep(kind, duration: 1.0)
        // 片付けている間は何も重ねない
        show(.message(Copy.confirmed(kind), canUndo: false))
    }

    func answerNotTidy() {
        guard case .question(let kind) = card else { return }
        show(.suggestion(kind, index: 0))
    }

    func showAnother() {
        guard case .suggestion(let kind, let index) = card else { return }
        show(.suggestion(kind, index: (index + 1) % microTasks(for: kind).count))
    }

    func startCleaning(_ kind: AreaKind) { onStartCleaning(kind) }

    // MARK: - あとでやる

    func postpone(_ kind: AreaKind) { show(.later(kind)) }

    func promise(_ cue: CleaningPromise.Cue, for kind: AreaKind) {
        let date = cue.time.date(on: clock.now, calendar: .current)
        before = room.record
        room.markAnswered(kind, promise: CleaningPromise(kind: kind, cue: cue, date: date))
        say(Copy.promised(cue), canUndo: true)
        Task {
            let wasDenied = notifications.isDenied
            await notifications.allowPromise()
            if notifications.isDenied, !wasDenied { say(Copy.promisedWithoutNotice, canUndo: true) }
        }
    }

    func skipToday(_ kind: AreaKind) {
        before = room.record
        room.markAnswered(kind)
        say(Copy.skippedToday, canUndo: true)
    }

    /// 予定だけをやめる。まだ答えていない問いには触れない
    func cancelPromise(_ promise: CleaningPromise) {
        before = room.record
        room.cancelPromise(promise.kind)
        say(Copy.promiseCanceled, canUndo: true)
    }

    // MARK: - 記録を直す

    /// 画面より早く汚れていた
    func markDirty(_ kind: AreaKind) {
        guard !stage.isBusy else { return }
        before = room.record
        room.markDirty(kind)
        stage.move(to: .overview, over: 0.8)
        say(Copy.markedDirty(kind), canUndo: true)
    }

    func undo() {
        guard !stage.isBusy, let before else { return }
        room.restore(before)
        self.before = nil
        showBase()
    }

    // MARK: - しばらく休む

    func endAway() {
        clock.returnToNow()
        settings.endAway(now: clock.now)
        showBase()
    }

    // MARK: - 区画に寄る

    func focus(_ kind: AreaKind) {
        guard !stage.isBusy, stage.tracked.contains(kind) else { return }
        leavePlan()
        stage.move(to: .focus(kind))
        stage.onEvent(.land)
        show(.focus(kind))
    }

    func leaveFocus() {
        guard !stage.isBusy else { return }
        stage.move(to: .overview)
        showBase()
    }

    func tapOutside() { if isFocused { leaveFocus() } }

    /// 指でこすれない人のための、同じ意味の操作
    func sweepFocused() {
        guard let focusedKind else { return }
        stage.sweep(focusedKind, duration: 1.4)
    }

    func didClean(_ kind: AreaKind) {
        let isConfirmation = isConfirming
        isConfirming = false
        before = room.record
        room.markClean(kind, isConfirmation: isConfirmation)
        say(isConfirmation ? Copy.confirmed(kind) : Copy.wiped(kind), canUndo: true)
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            if case .focus(kind) = stage.shot, focusedKind != kind { stage.move(to: .overview, over: 0.8) }
        }
    }

    // MARK: - 猫と遊ぶ

    func meetCat() {
        guard !stage.isBusy, !isPlaying else { return }
        leavePlan()
        if !isWithCat { stage.move(to: .cat, over: 0.6) }
        show(.cat(isPlaying: false))
    }

    func takeOutWand() {
        guard !stage.isBusy else { return }
        stage.takeOutWand()
        show(.cat(isPlaying: true))
    }

    func putWandAway() {
        stage.move(to: .cat, over: 0.6)
        show(.cat(isPlaying: false))
    }

    // MARK: - 視点

    func togglePlan() {
        guard !stage.isBusy else { return }
        withAnimation(.easeInOut(duration: 0.3)) { isPlan.toggle() }
        stage.move(to: isPlan ? .plan : .overview, over: 0.7)
        stage.onEvent(.land)
    }

    func leavePlan() { isPlan = false }
}
