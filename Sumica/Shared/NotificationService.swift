import Foundation
import Observation
import UserNotifications

/// 通知の許可を取り、記録が変わるたびに予約を組み直す。何をいつ送るかは `NoticePlan` が決める
@Observable
final class NotificationService {
    /// 端末の設定で、通知を断られている
    private(set) var isDenied = false

    @ObservationIgnored private let room: RoomStore
    @ObservationIgnored private let garage: GarageStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let clock: AppClock

    init(room: RoomStore, garage: GarageStore, settings: SettingsStore, clock: AppClock) {
        self.room = room
        self.garage = garage
        self.settings = settings
        self.clock = clock
        room.onChange = { [weak self] in self?.reschedule() }
        garage.onChange = { [weak self] in self?.reschedule() }
        settings.onChange = { [weak self] in self?.reschedule() }
    }

    /// 朝の掃除の通知
    func setCleaning(_ isOn: Bool) async {
        let isGranted = isOn ? await requestAuthorization() : false
        settings.isNotificationOn = isGranted
    }

    private func requestAuthorization() async -> Bool {
        let isGranted = await NotificationScheduler.requestAuthorization()
        isDenied = !isGranted
        return isGranted
    }

    /// 約束を通知できるよう、まだ聞いていなければ許可を求める。
    /// 時間を進めている間は本物の通知を予約しないので聞かない
    func allowPromise() async {
        guard !clock.isTraveling, await NotificationScheduler.authorizationStatus() == .notDetermined else { return }
        if await requestAuthorization() { reschedule() }
    }

    /// ごみの日の通知を入れる・切る。前の夜と朝をまとめて扱う
    func setPickup(eve: Bool? = nil, morning: Bool? = nil) async {
        let isGranted = eve == true || morning == true ? await requestAuthorization() : true
        garage.update {
            $0.hasChosenNotification = true
            if let eve { $0.isEveOn = eve && isGranted }
            if let morning { $0.isMorningOn = morning && isGranted }
        }
    }

    func refresh() async {
        reschedule()
        isDenied = await NotificationScheduler.authorizationStatus() == .denied
    }

    private func reschedule() {
        guard !clock.isTraveling else { return }
        NotificationScheduler.cancelAll()
        guard let record = room.record else { return }
        let now = clock.now, away = settings.away(at: now)
        for promise in record.promises where promise.date > now && !settings.aways.contains(promise.date) { NotificationScheduler.schedule(promise) }
        let request = NoticePlan.Request(
            areas: room.areas(asOf: away?.until ?? now), createdAt: record.createdAt, days: record.cleaningDays,
            isAnsweredToday: room.isAnsweredToday, askedToday: room.today?.kind, handledToday: room.today?.handled ?? [],
            cleaning: settings.isNotificationOn ? settings.notificationTime : nil,
            bins: garage.bins, eve: garage.record.isEveOn ? garage.record.eveTime : nil,
            pickup: garage.record.isMorningOn ? garage.record.morningTime : nil,
            aways: settings.aways, closures: garage.record.closures
        )
        NotificationScheduler.schedule(NoticePlan.make(request, now: now, calendar: .current))
    }
}
