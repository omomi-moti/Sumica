import Observation
import SwiftUI

/// はじめて使うとき。場所を選び、最後の掃除を答えると、図面が部屋に立ち上がる
@Observable
final class OnboardingViewModel {
    enum Step: Equatable {
        case choosing, lastCleaned, assembling, askingNotification
    }

    private(set) var step: Step = .choosing
    private(set) var selection = Set(AreaKind.allCases)
    /// 最後の1か所を外そうとした。外れない理由を画面に出す
    private(set) var isKeepingLast = false

    @ObservationIgnored var onFinish: () -> Void = {}
    @ObservationIgnored private let room: RoomStore
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private let stage: RoomStage

    @ObservationIgnored private let settings: SettingsStore

    init(room: RoomStore, settings: SettingsStore, notifications: NotificationService, stage: RoomStage) {
        self.room = room
        self.settings = settings
        self.notifications = notifications
        self.stage = stage
    }

    var notificationTime: String { Copy.clock(settings.notificationTime) }

    func begin() {
        step = .choosing
        selection = Set(AreaKind.allCases)
        isKeepingLast = false
        stage.tracked = selection
        stage.showBlueprint()
    }

    func toggle(_ kind: AreaKind) {
        guard step == .choosing else { return }
        if selection.contains(kind) {
            guard selection.count > 1 else {
                isKeepingLast = true
                AccessibilityNotification.Announcement(Copy.keepLast).post()
                return
            }
            selection.remove(kind)
        } else {
            selection.insert(kind)
        }
        isKeepingLast = false
        stage.tracked = selection
        stage.onEvent(.land)
    }

    func confirmSelection() { step = .lastCleaned }

    func answer(_ answer: LastCleaned) {
        room.createRoom(kinds: AreaKind.allCases.filter(selection.contains), lastCleanedAgo: answer.elapsed)
        step = .assembling
        stage.assemble()
    }

    func didAssemble() {
        Task {
            // 埃が積もるのを見せてから、次の話をする
            try? await Task.sleep(for: .seconds(1.6))
            if step == .assembling { step = .askingNotification }
        }
    }

    func finish(wantsNotification: Bool) {
        // 断ったときは、前に入れていた通知も切る
        Task { await notifications.setCleaning(wantsNotification) }
        onFinish()
    }
}
