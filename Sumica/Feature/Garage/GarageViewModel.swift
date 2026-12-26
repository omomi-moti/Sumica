import Observation
import SwiftUI

/// ガレージ。ごみが溜まる → 前の夜にまとめる → 朝に出す、の3つの場面で、次にすることを1つだけ伝える
@Observable
final class GarageViewModel {
    enum Card: Equatable {
        /// ごみの日を1つも決めていない
        case setUp
        case eve([TrashKind])
        /// 明日の分はまとめてある
        case ready([TrashKind])
        case today([TrashKind])
        /// 締め切りを過ぎた。出したのに押し忘れたのかもしれない
        case late([TrashKind])
        /// 過ぎた収集日の分を、まだ聞けていない
        case missed([TrashKind], Date)
        /// ごみの日を決めたあとに一度だけ、通知を入れるか聞く
        case askNotice
        /// 家を空けている
        case away(until: Date)
        case quiet
        case truck([TrashKind])
        case message(String, note: String?, canUndo: Bool)
        case focus(TrashKind)
    }

    private(set) var card: Card = .quiet

    @ObservationIgnored var onEditPickupDays: () -> Void = {}

    @ObservationIgnored private let garage: GarageStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private var cardTask: Task<Void, Never>?
    /// 取り消せるよう、出す前の記録を持っておく
    @ObservationIgnored private var before: [TrashBin] = []

    init(garage: GarageStore, settings: SettingsStore, notifications: NotificationService, clock: AppClock, stage: RoomStage) {
        self.garage = garage
        self.settings = settings
        self.notifications = notifications
        self.clock = clock
        self.stage = stage
    }

    // MARK: - 表示

    var viewing: String? { clock.isTraveling ? Copy.viewing(clock.momentLabel) : nil }
    var greeting: String { Copy.greeting(hour: clock.hour) }
    var kinds: [TrashKind] { garage.bins.map(\.kind) }
    var focusedKind: TrashKind? { if case .focus(let kind) = card { kind } else { nil } }
    var isFocused: Bool { focusedKind != nil }
    /// 寄っているときと、収集車が来ている間は、名札で隠さない
    var showsLabels: Bool { if case .truck = card { false } else { !isFocused } }
    var deadline: String { Copy.clock(garage.record.deadline) }

    /// 時間を進めている間も変わる。いま一番近いごみの日
    var headline: String {
        if case .truck = card { return Copy.garageTruck }
        let today = garage.dueToday
        if !today.isEmpty { return Copy.garageToday(today) }
        let tomorrow = garage.dueTomorrow
        if !tomorrow.isEmpty { return Copy.garageTomorrow(tomorrow) }
        let nearest = kinds.compactMap { kind in nextDate(kind).map { (kind, $0) } }.min { $0.1 < $1.1 }
        guard let (kind, date) = nearest else { return Copy.garageEmpty }
        return Copy.garageNext(kind, Copy.when(date, now: clock.now))
    }

    func fill(_ kind: TrashKind) -> Double { garage.fill(kind) }

    private func nextDate(_ kind: TrashKind) -> Date? {
        switch garage.phase(kind) {
        case .unset: nil
        case .quiet(let next): next
        case .eve: Calendar.current.date(byAdding: .day, value: 1, to: clock.now)
        case .today: clock.now
        }
    }

    /// 名札に出す、次のごみの日
    func when(_ kind: TrashKind) -> String { nextDate(kind).map { Copy.when($0, now: clock.now) } ?? Copy.notSet }
    func isDue(_ kind: TrashKind) -> Bool {
        switch garage.phase(kind) {
        case .today, .eve: true
        default: false
        }
    }

    func label(_ kind: TrashKind) -> String { Copy.fillLabel(kind, fill(kind), nextDate(kind).map { Copy.when($0, now: clock.now) }) }
    func hasPickup(_ kind: TrashKind) -> Bool { garage.bin(kind)?.weekdays.isEmpty == false }
    func nextLabel(_ kind: TrashKind) -> String? { nextDate(kind).map { Copy.nextPickup(Copy.date($0)) } }
    func lastTaken(_ kind: TrashKind) -> String {
        garage.bin(kind)?.takenOutAt.map { Copy.lastTaken(Copy.elapsed(since: $0, now: clock.now)) } ?? Copy.neverTaken
    }

    /// 実物が画面より多い、または少ないときだけ、直すボタンを出す
    enum Correction { case full, room }
    func correction(_ kind: TrashKind) -> Correction? {
        if garage.isFresh(kind) { return nil }
        return fill(kind) < 0.95 ? .full : .room
    }

    func isBagged(_ kinds: [TrashKind]) -> Bool { kinds.allSatisfy(garage.isBagged) }

    /// 逃すと先になるごみだけ、次の日付を添える
    func rareNext(_ kinds: [TrashKind], after day: Date) -> String? {
        NoticePlan.rare(kinds.compactMap(garage.bin), after: Calendar.current.startOfDay(for: day), garage.calendar)
            .map { Copy.rareNext($0.kind, Copy.date($0.next)) }
    }
    var now: Date { clock.now }
    func soonest(_ kinds: [TrashKind]) -> String {
        kinds.compactMap { garage.next($0, after: clock.now) }.min().map(Copy.date) ?? ""
    }

    struct Day: Identifiable {
        let id: Int
        let name: String
        let isToday: Bool
        let kinds: [TrashKind]
    }

    /// 今日から7日分のごみの日
    var week: [Day] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: clock.now)
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map {
                Day(id: offset, name: Copy.weekday(calendar.component(.weekday, from: $0)), isToday: offset == 0, kinds: garage.pickups(on: $0))
            }
        }
    }

    /// タブの印。今すぐできることがあるときだけ付ける
    var hasTask: Bool {
        switch baseCard {
        case .today, .late, .missed: true
        case .eve: clock.hour >= 17
        default: false
        }
    }

    // MARK: - カードの切り替え

    private var baseCard: Card {
        if let away = settings.away(at: clock.now) { return .away(until: away.until) }
        guard garage.hasPickupDays else { return .setUp }
        if !garage.record.hasChosenNotification, !clock.isTraveling { return .askNotice }
        let today = garage.dueToday
        if !today.isEmpty {
            let isLate = garage.record.deadline.date(on: Calendar.current.startOfDay(for: clock.now), calendar: .current) < clock.now
            return isLate ? .late(today) : .today(today)
        }
        if let missed = garage.missed { return .missed(missed.kinds, missed.date) }
        let tomorrow = garage.dueTomorrow, loose = tomorrow.filter { !garage.isBagged($0) }
        if !loose.isEmpty { return .eve(loose) }
        return tomorrow.isEmpty ? .quiet : .ready(tomorrow)
    }

    private func show(_ next: Card, thenBaseAfter seconds: Double? = nil) {
        cardTask?.cancel()
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { card = next }
        guard let seconds else { return }
        cardTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { showBase() }
        }
    }

    func showBase() {
        if case .truck = card, stage.garage.isCollecting { return }
        show(baseCard)
    }

    func refresh() {
        switch card {
        case .truck, .message, .focus: break
        default: if card != baseCard { showBase() }
        }
    }

    func returnToNow() {
        clock.returnToNow()
        stage.move(to: .garage)
        showBase()
    }

    func editPickupDays() { onEditPickupDays() }

    // MARK: - まとめる・出す

    /// 前の夜で、まだまとめていない
    func canBag(_ kind: TrashKind) -> Bool { garage.phase(kind) == .eve && !garage.isBagged(kind) }

    func bag(_ kinds: [TrashKind]) {
        garage.bag(kinds)
        if isFocused { stage.move(to: .garage, over: 0.6) }
        stage.onEvent(.begin)
        showBase()
    }

    func unbag(_ kinds: [TrashKind]) {
        garage.unbag(kinds)
        showBase()
    }

    /// 出してきた。`pickup` は、どの収集日の分か。分からなければ、いま聞いている分とみなす
    func takeOut(_ kinds: [TrashKind], for pickup: Date? = nil) {
        guard !stage.isBusy, !kinds.isEmpty else { return }
        before = garage.bins
        stage.move(to: .garage, over: 0.6)
        // 置き場がまだ無いと、収集車はその場で帰る。カードと記録を先に済ませておく
        show(.truck(kinds))
        garage.takeOut(kinds, for: pickup)
        stage.collect(kinds)
    }

    func didCollect() {
        guard case .truck(let kinds) = card else { return }
        // 前の夜に出したときは、明日の分がもう済んでいる
        let next = kinds.count == 1 ? nextLabel(kinds[0]) : nil
        show(.message(Copy.tookOut(kinds), note: next, canUndo: true), thenBaseAfter: 6)
    }

    /// 押し間違いを戻す
    func undo() {
        garage.restore(before)
        showBase()
    }

    func skip(_ kinds: [TrashKind], for pickup: Date? = nil) {
        before = garage.bins
        garage.skip(kinds, for: pickup)
        show(.message(Copy.skipped(soonest(kinds)), note: nil, canUndo: true), thenBaseAfter: 6)
    }

    /// 通知のボタンを押した。古い通知でも、その通知が知らせた収集日の分だけを記録する。
    /// `isShown` はガレージを見せてよいとき。掃除の最中は、記録だけを付ける
    func perform(_ action: NotificationScheduler.Action?, _ target: TrashTarget?, isShown: Bool) {
        guard let action, let target else { return }
        let kinds = target.kinds.filter { garage.isOpen($0, for: target.pickup) }
        guard !kinds.isEmpty else { return }
        switch action {
        // 過ぎた分は、いまからまとめても出せない
        case .bagged: if target.pickup >= Calendar.current.startOfDay(for: clock.now) { garage.bag(kinds, for: target.pickup) }
        case .takenOut:
            if isShown, !stage.isBusy { return takeOut(kinds, for: target.pickup) }
            garage.takeOut(kinds, for: target.pickup)
        }
        if isShown { showBase() }
    }

    // MARK: - 通知と休み

    func chooseNotice(_ wantsNotice: Bool) {
        Task {
            if wantsNotice { await notifications.setPickup(eve: true, morning: true) } else { await notifications.setPickup() }
            if wantsNotice, notifications.isDenied {
                show(.message(Copy.noticeDenied, note: nil, canUndo: false), thenBaseAfter: 4)
            } else {
                showBase()
            }
        }
    }

    func endAway() {
        clock.returnToNow()
        settings.endAway(now: clock.now)
        showBase()
    }

    // MARK: - 1種類に寄る

    func focus(_ kind: TrashKind) {
        guard !stage.isBusy else { return }
        stage.move(to: .bin(kind))
        stage.garage.poke(kind)
        stage.onEvent(.land)
        show(.focus(kind))
    }

    func leaveFocus() {
        guard isFocused else { return }
        stage.move(to: .garage)
        showBase()
    }

    func correct(_ kind: TrashKind, _ correction: Correction) {
        garage.correct(kind, to: correction == .full ? 1 : 0.7)
        stage.garage.poke(kind)
        stage.move(to: .garage, over: 0.8)
        show(.message(Copy.corrected, note: nil, canUndo: false), thenBaseAfter: 2.6)
    }
}
