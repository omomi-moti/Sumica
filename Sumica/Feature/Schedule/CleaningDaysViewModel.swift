import Foundation
import Observation

/// 掃除の曜日と、朝の通知。曜日は `RoomStore`、通知の時刻は `SettingsStore` が持つ
@Observable
final class CleaningDaysViewModel {
    @ObservationIgnored private let room: RoomStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let notifications: NotificationService

    init(room: RoomStore, settings: SettingsStore, notifications: NotificationService) {
        self.room = room
        self.settings = settings
        self.notifications = notifications
    }

    var kinds: [AreaKind] { room.areas.map(\.kind) }
    func days(for kind: AreaKind) -> Set<Int> { room.cleaningDays[kind] ?? [] }

    func toggle(_ day: Int, for kind: AreaKind) {
        room.setCleaningDays(days(for: kind).symmetricDifference([day]), for: kind)
    }

    var isNotificationOn: Bool {
        get { settings.isNotificationOn }
        set { Task { await notifications.setCleaning(newValue) } }
    }

    var notificationTime: Date {
        get { settings.notificationTime.pickerDate }
        set { settings.notificationTime = ClockTime(newValue, calendar: .current) }
    }

    var isNotificationDenied: Bool { notifications.isDenied }
}
