import Observation
import SwiftUI
import UIKit

/// 掃除中の画面。手がふさがっているので、押すのは最後の「終わった」だけ。
/// それまでは時間とともに、画面の部屋がひとりでに片付いていく
@Observable
final class CleaningViewModel {
    enum Phase: Equatable {
        case cleaning, finishing
        case done(minutes: Int)
    }

    private(set) var kind: AreaKind = .floor
    private(set) var phase: Phase = .cleaning
    private(set) var startedAt = Date.distantPast
    /// 鳴っている楽器の数
    private(set) var instruments = 0
    private(set) var isComparing = false
    /// 掃除を始めたときに決め、終わるまで変えない
    private(set) var mood: MusicMood = .day
    /// 画面の部屋がすっかり綺麗になった。本当の掃除は続いているかもしれないので、終わりは決めない
    var isRoomClean: Bool { strokes >= total }

    /// 途中でやめたときだけ、伝える言葉を渡す
    @ObservationIgnored var onClose: (String?) -> Void = { _ in }

    @ObservationIgnored private let room: RoomStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let sound: SoundPlayer
    private var strokes = 0
    private var total = 1
    @ObservationIgnored private var dirtinessBefore: Float = 0
    /// 取り消せるよう、掃除を始める前の記録を持っておく
    @ObservationIgnored private var before: RoomRecord?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init(room: RoomStore, settings: SettingsStore, clock: AppClock, stage: RoomStage, sound: SoundPlayer) {
        self.room = room
        self.settings = settings
        self.clock = clock
        self.stage = stage
        self.sound = sound
    }

    var isMuted: Bool { settings.isMuted }

    func start(_ kind: AreaKind) {
        let session = CleaningSession(kind: kind, startedAt: clock.realNow)
        room.beginSession(session)
        resume(session)
    }

    /// 始めた時刻から数え直すので、途中でアプリが終了していても、そこまでの分に追いつく
    func resume(_ session: CleaningSession) {
        kind = session.kind
        phase = .cleaning
        startedAt = session.startedAt
        before = room.record
        strokes = 0
        instruments = 0
        isComparing = false
        dirtinessBefore = Float(room.dirtiness(of: kind))
        stage.move(to: .focus(kind), over: 0.6)
        stage.beginSession(kind)
        // 区画と日付を種にするので、同じ場所でも日ごとに違う曲になる
        let day = clock.now.dayKey
        mood = settings.music ?? .at(hour: clock.hour)
        total = CleaningPace.strokesToClean(kind, bar: mood.secondsPerBar)
        sound.startSong(mood, seed: "\(kind.rawValue)-\(day)", key: Song.key(for: kind.rawValue), startedAt: startedAt)
        // 置いたまま掃除するので、画面を消さない
        UIApplication.shared.isIdleTimerDisabled = true
        ticker = Task {
            while !Task.isCancelled {
                advance()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// 経過時間に合わせて部屋を進める。裏に回っていた間の分も、戻ったときに追いつく
    private func advance() {
        guard phase == .cleaning else { return }
        let elapsed = clock.realNow.timeIntervalSince(startedAt)
        let gains = CleaningPace.layerGains(at: elapsed, bar: mood.secondsPerBar)
        sound.setGains(gains)
        let count = gains.count { $0 > 0 }
        if count != instruments { withAnimation(.spring(duration: 0.4, bounce: 0.4)) { instruments = count } }
        let reached = CleaningPace.strokeCount(at: elapsed, bar: mood.secondsPerBar)
        guard reached > strokes else { return }
        // 綺麗になるまでは1筆ずつ追いつく。そのあとの分は、まとめて飛ばしてよい
        withAnimation(.easeInOut(duration: 0.4)) { strokes = strokes < total ? strokes + 1 : reached }
        stage.advanceSession(stroke: strokes, of: total)
    }

    /// 「終わった」。残りをまとめて片付ける
    func finish() {
        guard phase == .cleaning else { return }
        withAnimation(.spring(duration: 0.4)) { phase = .finishing }
        stage.finishSession()
    }

    func didClean() {
        let minutes = Int(clock.realNow.timeIntervalSince(startedAt) / 60)
        room.markClean(kind, isConfirmation: false)
        rest()
        withAnimation(.spring(duration: 0.5, bounce: 0.25)) { phase = .done(minutes: minutes) }
    }

    func quit() {
        guard phase == .cleaning else { return }
        room.markPartlyClean(kind, ratio: CleaningPace.kept(afterStrokes: strokes, of: total))
        sound.stopSong()
        rest()
        stage.endSession()
        onClose(strokes > 0 ? Copy.kept : nil)
    }

    /// 間違えて「終わった」を押した
    func undo() {
        guard let before else { return }
        room.restore(before)
        compare(false)
        stage.endSession()
        onClose(Copy.undone)
    }

    private func rest() {
        ticker?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func close() {
        compare(false)
        stage.endSession()
        onClose(nil)
    }

    /// 押している間だけ、掃除前の部屋を見せる
    func compare(_ isOn: Bool) {
        guard isOn != isComparing else { return }
        withAnimation(.easeOut(duration: 0.15)) { isComparing = isOn }
        stage.peek = isOn ? (kind, dirtinessBefore) : nil
        stage.onEvent(.land)
    }

    func toggleMuted() {
        settings.isMuted.toggle()
        sound.isMuted = settings.isMuted
    }

    func resumeSound() { sound.resume() }
}
