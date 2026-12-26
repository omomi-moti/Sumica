import UserNotifications

/// 通知タップを受けて、話題になっている画面まで運ぶ
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    enum Destination {
        case room
        case garage(NotificationScheduler.Action?, TrashTarget?)
    }

    private let onOpen: @MainActor (Destination) -> Void

    init(onOpen: @escaping @MainActor (Destination) -> Void) {
        self.onOpen = onOpen
        super.init()
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.Action.register()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let id = response.actionIdentifier, content = response.notification.request.content
        let target = TrashTarget(userInfo: content.userInfo)
        await onOpen(content.categoryIdentifier.hasPrefix("trash-") ? .garage(NotificationScheduler.Action(rawValue: id), target) : .room)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
