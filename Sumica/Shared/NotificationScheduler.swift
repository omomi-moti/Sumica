import Foundation
import UserNotifications

/// ローカル通知の予約。何をいつ送るかは `NoticePlan` が決める。積み直すのは `NotificationService` の役目
enum NotificationScheduler {

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// 本人が「あとでやる」で頼んだ1通。朝の1通とは別に数える
    static func schedule(_ promise: CleaningPromise) {
        let content = UNMutableNotificationContent()
        content.body = Copy.promiseBody(promise)
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: promise.date)
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "promise-\(promise.kind.rawValue)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        ))
    }

    /// 通知を長押しして選べる操作。選ぶとアプリが前に開き、記録する
    enum Action: String {
        case bagged, takenOut

        var category: String { "trash-" + rawValue }
        private var title: String { self == .bagged ? Copy.bagged : Copy.takenOut }

        static func register() {
            let categories = [Action.bagged, .takenOut].map { action in
                UNNotificationCategory(
                    identifier: action.category,
                    actions: [UNNotificationAction(identifier: action.rawValue, title: action.title, options: [.foreground])], intentIdentifiers: []
                )
            }
            UNUserNotificationCenter.current().setNotificationCategories(Set(categories))
        }
    }

    static func schedule(_ notices: [NoticePlan.Notice]) {
        for notice in notices {
            let content = UNMutableNotificationContent()
            content.body = Copy.notice(notice)
            content.sound = .default
            let prefix: String
            switch notice.message {
            case .question, .cleaning: prefix = "daily"
            case .eve:
                prefix = "trash-eve"
                content.categoryIdentifier = Action.bagged.category
            case .pickup:
                prefix = "trash-day"
                content.categoryIdentifier = Action.takenOut.category
            }
            if let target = TrashTarget(notice) { content.userInfo = target.userInfo }
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: notice.date)
            UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "\(prefix)-\(Int(notice.date.timeIntervalSince1970))", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            ))
        }
    }
}

/// ごみの通知が、どの収集日のどの種類の話か。日がたってから押されても、その分だけを記録する
struct TrashTarget: Equatable {
    let kinds: [TrashKind]
    let pickup: Date

    init?(_ notice: NoticePlan.Notice) {
        guard let pickup = notice.pickup else { return nil }
        switch notice.message {
        case .eve(let kinds, _), .pickup(let kinds, _, _, _): self.kinds = kinds
        case .question, .cleaning: return nil
        }
        self.pickup = pickup
    }

    var userInfo: [String: Any] { ["kinds": kinds.map(\.rawValue), "pickup": pickup.timeIntervalSince1970] }

    /// ごみの通知でなければ入っていないので、nil
    nonisolated init?(userInfo: [AnyHashable: Any]) {
        guard let kinds = userInfo["kinds"] as? [String], let pickup = userInfo["pickup"] as? Double else { return nil }
        self.kinds = kinds.compactMap(TrashKind.init)
        self.pickup = Date(timeIntervalSince1970: pickup)
    }
}
