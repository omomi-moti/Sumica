import Foundation
import Observation

/// 部屋の記録。区画・間取り・掃除の曜日・今日の問い・約束を持つ。
/// すべての画面がここを見て、変更もここを通す。画面のことは知らない
@Observable
final class RoomStore {
    /// まだ部屋を作っていなければ nil
    private(set) var record: RoomRecord?

    /// 記録が変わった。通知を組み直すために使う
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored var onSaveFailed: () -> Void = {}

    @ObservationIgnored private let repository: any RoomRepository
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock
    /// 時間を進める前の記録
    @ObservationIgnored private var present: RoomRecord?
    /// 部屋を作る前に見せる間取り。作るときもこれを使うので、3D の家具と id がずれない
    @ObservationIgnored private let blank = RoomLayout.initial

    /// 記録を読めないときは投げる。空の部屋から始めると、次の保存で元の記録を消してしまう
    init(repository: any RoomRepository, settings: SettingsStore, clock: AppClock) throws {
        self.repository = repository
        self.settings = settings
        self.clock = clock
        let saved = try repository.load()
        record = saved?.withoutFuture(now: clock.realNow)
        if record?.session?.isResumable(now: clock.realNow) == false { record?.session = nil }
        if let record, record != saved { try repository.save(record) }
        clock.onTravel { [weak self] in self?.present = self?.record } arrive: { [weak self] in self?.returnToPresent() }
    }

    // MARK: - 保存

    private func update(_ edit: (inout RoomRecord) -> Void) {
        guard var next = record else { return }
        edit(&next)
        // 日ごとの記録は直近だけ残す。時間を進めている間も、本当の今日を基準にする
        let oldest = clock.realNow.dayKey - 7 * 86_400
        next.days = next.days.filter { $0.key > oldest }
        record = next
        save()
    }

    /// 画面に出ている記録を、そのまま全部書く。失敗したあとにもう一度呼べば、取りこぼしなく保存できる
    func save() {
        do {
            if let record {
                try repository.save(present.map { record.returned(to: $0) } ?? record)
            } else {
                try repository.delete()
            }
        } catch {
            onSaveFailed()
        }
        onChange()
    }

    /// 未来で付けた記録は、今に持ち帰らない
    private func returnToPresent() {
        guard let present else { return }
        record = record?.returned(to: present)
        self.present = nil
        save()
    }

    // MARK: - 区画と汚れ

    var hasRoom: Bool { record != nil }
    var layout: RoomLayout { record?.layout ?? blank }
    var areas: [AreaSnapshot] { areas(asOf: clock.now) }
    func area(_ kind: AreaKind) -> AreaSnapshot? { areas.first { $0.kind == kind } }

    /// `now` までに休んだ分を除いた、区画の状態
    func areas(asOf now: Date) -> [AreaSnapshot] { record?.areas.map { snapshot($0, asOf: now) } ?? [] }

    /// 休んだ分を除く前の、記録したままの区画。先の時刻の状態を、別の場所で計算するときに渡す
    var recordedAreas: [AreaSnapshot] { record?.areas.map { snapshot($0, cleanAt: $0.lastVerifiedCleanAt) } ?? [] }

    private func snapshot(_ area: RoomRecord.Area, asOf now: Date) -> AreaSnapshot {
        snapshot(area, cleanAt: settings.aways.shifted(area.lastVerifiedCleanAt, asOf: now))
    }

    private func snapshot(_ area: RoomRecord.Area, cleanAt: Date) -> AreaSnapshot {
        AreaSnapshot(id: area.id, kind: area.kind, lastVerifiedCleanAt: cleanAt, halfLife: Tuning.halfLife(for: area.kind) * settings.pace)
    }

    func dirtiness(of kind: AreaKind) -> Double {
        area(kind).map { Upkeep.dirtiness(of: $0, now: clock.now) } ?? 0
    }

    /// 最後に掃除した時刻。記録がなければ、最後に綺麗だと確かめた時刻で代える
    func cleanedAt(_ kind: AreaKind) -> Date? { record?.areas.first { $0.kind == kind }.map { $0.cleanedAt ?? $0.lastVerifiedCleanAt } }

    var averageDirtiness: Double {
        let areas = areas, now = clock.now
        guard !areas.isEmpty else { return 0 }
        return areas.reduce(0) { $0 + min(Upkeep.dirtiness(of: $1, now: now), Tuning.dirtinessDisplayCap) } / Double(areas.count)
    }

    var worstArea: AreaKind? { Upkeep.dirtiest(areas, at: clock.now)?.kind }

    // MARK: - 部屋をつくる・間取りを変える

    func createRoom(kinds: [AreaKind], lastCleanedAgo elapsed: TimeInterval) {
        let now = clock.realNow, cleanedAt = now.addingTimeInterval(-elapsed)
        record = RoomRecord(
            createdAt: now, areas: kinds.map { RoomRecord.Area(kind: $0, lastVerifiedCleanAt: cleanedAt, cleanedAt: cleanedAt) }, layout: blank
        )
        save()
    }

    func reset() {
        record = nil
        save()
    }

    /// 間取りを変える。足した区画は、いま綺麗な状態から始まる。なくした区画は、記録も曜日も約束も消す。
    /// `before` は模様替えを始める前の記録。途中で保存したあとに区画を戻しても、元の記録が残る
    func apply(_ layout: RoomLayout, over before: RoomRecord? = nil) {
        guard let record, layout != record.layout else { return }
        let base = before ?? record, now = clock.realNow
        let old = Set(base.layout.zones.map(\.kind)), new = Set(layout.zones.map(\.kind))
        update {
            $0 = base
            $0.layout = layout
            $0.areas.removeAll { !new.contains($0.kind) }
            $0.cleaningDays = $0.cleaningDays.filter { new.contains($0.key) }
            $0.promises.removeAll { !new.contains($0.kind) }
            // 最初に選ばなかった区画は、間取りにあっても記録しない。記録していた区画がすべてなくなったら、残った区画を記録する
            let added = $0.areas.isEmpty ? new : new.subtracting(old)
            for kind in added where !$0.areas.contains(where: { $0.kind == kind }) {
                $0.areas.append(RoomRecord.Area(kind: kind, lastVerifiedCleanAt: now, cleanedAt: now))
            }
            $0.areas = AreaKind.allCases.compactMap { [areas = $0.areas] kind in areas.first { $0.kind == kind } }
        }
    }

    // MARK: - 掃除の記録

    private func edit(_ kind: AreaKind, in record: inout RoomRecord, _ change: (inout RoomRecord.Area) -> Void) {
        if let i = record.areas.firstIndex(where: { $0.kind == kind }) { change(&record.areas[i]) }
    }

    /// 綺麗になった。確認だけのときは、掃除した時刻にも回数にも数えない
    func markClean(_ kind: AreaKind, isConfirmation: Bool) {
        let question = questionArea, now = clock.now
        update {
            $0.log(question, on: now.dayKey, isAnswered: isConfirmation || kind == question)
            $0.promises.removeAll { $0.kind == kind }
            $0.session = nil
            edit(kind, in: &$0) {
                $0.lastVerifiedCleanAt = now
                guard !isConfirmation else { return }
                $0.cleanedAt = now
                $0.cleanedCount += 1
            }
        }
    }

    /// 途中でやめた。見えていた分だけ綺麗にする
    func markPartlyClean(_ kind: AreaKind, ratio: Double) {
        guard ratio > 0, let area = area(kind) else { return update { $0.session = nil } }
        let question = questionArea, now = clock.now
        let cleanAt = Upkeep.partiallyCleaned(lastVerifiedCleanAt: area.lastVerifiedCleanAt, now: now, ratio: ratio, halfLife: area.halfLife)
        update {
            if kind == question { $0.log(question, on: now.dayKey, isAnswered: true) }
            $0.session = nil
            edit(kind, in: &$0) {
                $0.lastVerifiedCleanAt = settings.aways.unshifted(cleanAt, asOf: now)
                $0.cleanedAt = now
            }
        }
    }

    /// 画面より早く汚れた。最後に掃除した時刻は変えず、汚れだけを目立つところまで進める
    func markDirty(_ kind: AreaKind) {
        guard let area = area(kind) else { return }
        let now = clock.now, dirtyAt = min(area.lastVerifiedCleanAt, now.addingTimeInterval(-area.halfLife * 2))
        update { edit(kind, in: &$0) { $0.lastVerifiedCleanAt = settings.aways.unshifted(dirtyAt, asOf: now) } }
    }

    /// 押し間違いを取り消す。間取りと曜日は、いまのまま残す
    func restore(_ old: RoomRecord) {
        update {
            $0.areas = $0.areas.map { area in old.areas.first { $0.id == area.id } ?? area }
            $0.days = old.days
            $0.promises = old.promises
        }
    }

    // MARK: - 掃除の途中

    /// 掃除の途中でアプリが終了しても続けられるよう、始めたことを残す
    func beginSession(_ session: CleaningSession) { update { $0.session = session } }

    // MARK: - 今日の問い

    /// 今日聞いた場所と、その返事
    var today: RoomRecord.Day? { record?.days[clock.now.dayKey] }
    private var startOfDay: Date { Calendar.current.startOfDay(for: clock.now) }

    /// 今日が掃除の日で、まだ返事をしていない場所
    private var dueToday: [AreaKind] {
        let handled = today?.handled ?? []
        return CleaningSchedule.due(areas, on: startOfDay, days: cleaningDays, calendar: .current).filter { !handled.contains($0) }
    }

    /// 掃除の日なら、その場所を順に聞く。それ以外は1日1か所。
    /// 「0:00 時点で最も汚れていた区画」は、その区画を掃除すると時刻が上書きされて再計算できなくなる。
    /// 掃除で状態を変える直前に、その日の答えを控えておく
    var questionArea: AreaKind? {
        CleaningSchedule.question(areas, on: startOfDay, days: cleaningDays, handled: today?.handled ?? [], asked: today?.kind, calendar: .current)
    }

    /// 聞いている場所が、今日の掃除の日にあたる
    var isQuestionScheduled: Bool { !dueToday.isEmpty }
    /// 掃除の日を決めていて、今日は何も聞かない
    var isRestDay: Bool { !cleaningDays.isEmpty && questionArea == nil }
    var isAnsweredToday: Bool { dueToday.isEmpty && today?.isAnswered ?? false }

    /// 「今日はやらない」「あとでやる」と答えた。その場所のほかの問いや約束には触れない
    func markAnswered(_ kind: AreaKind, promise: CleaningPromise? = nil) {
        let isQuestion = kind == questionArea, now = clock.now
        update {
            if isQuestion { $0.log(kind, on: now.dayKey, isAnswered: true) }
            $0.promises.removeAll { $0.kind == kind }
            if let promise { $0.promises.append(promise) }
        }
    }

    func cancelPromise(_ kind: AreaKind) { update { $0.promises.removeAll { $0.kind == kind } } }

    /// 今日の約束を、時刻の早い順に。日をまたいだら、何も言わずに忘れる
    var todaysPromises: [CleaningPromise] {
        (record?.promises ?? []).filter { Calendar.current.isDate($0.date, inSameDayAs: clock.now) }.sorted { $0.date < $1.date }
    }

    // MARK: - 掃除の曜日

    var cleaningDays: CleaningSchedule.Days { record?.cleaningDays ?? [:] }

    func setCleaningDays(_ days: Set<Int>, for kind: AreaKind) { update { $0.cleaningDays[kind] = days.isEmpty ? nil : days } }

    /// その日に掃除する場所
    func cleanings(on day: Date) -> [AreaKind] {
        areas.map(\.kind).filter { CleaningSchedule.isScheduled($0, on: day, days: cleaningDays, calendar: .current) }
    }
}

private extension RoomRecord {
    /// その日に聞いた区画を控える
    mutating func log(_ question: AreaKind?, on day: Int, isAnswered: Bool) {
        guard let question else { return }
        var entry = days[day] ?? Day(kind: question)
        entry.kind = question
        if isAnswered {
            entry.isAnswered = true
            entry.handled = (entry.handled ?? []) + [question]
        }
        days[day] = entry
    }

    /// 時間を進めている間の変更のうち、間取りと曜日だけを残して、進める前に戻す
    func returned(to present: RoomRecord) -> RoomRecord {
        var next = present
        next.layout = layout
        next.cleaningDays = cleaningDays
        return next
    }

    /// 端末の時計を戻したときは、未来の日時が残っている
    func withoutFuture(now: Date) -> RoomRecord {
        var next = self
        for i in next.areas.indices { 
            next.areas[i].lastVerifiedCleanAt = min(next.areas[i].lastVerifiedCleanAt, now)
            next.areas[i].cleanedAt = next.areas[i].cleanedAt.map { min($0, now) }
        }
        next.days = next.days.filter { $0.key <= now.dayKey }
        // 約束はその日のうちのものしか無い
        next.promises.removeAll { $0.date.dayKey > now.dayKey }
        return next
    }
}
