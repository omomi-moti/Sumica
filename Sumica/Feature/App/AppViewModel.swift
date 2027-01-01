import Observation
import SwiftUI

/// Store と ViewModel を組み立てて、画面を切り替える。各画面の中身は、それぞれの ViewModel が持つ
@Observable
final class AppViewModel {
    enum Screen: Equatable {
        case onboarding, room, garage, cleaning, timeTravel, remodel
    }

    enum Tab { case room, garage }

    enum Sheet: String, Identifiable {
        case settings, cleaningDays, pickupDays, away
        var id: Self { self }
    }

    let stage: RoomStage
    let onboarding: OnboardingViewModel
    let room: RoomViewModel
    let garage: GarageViewModel
    let cleaning: CleaningViewModel
    let timeTravel: TimeTravelViewModel
    let remodel: RemodelViewModel

    @ObservationIgnored private let roomStore: RoomStore
    @ObservationIgnored private let garageStore: GarageStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private let widgets: WidgetUpdater
    @ObservationIgnored private let clock: AppClock

    private(set) var screen: Screen
    private(set) var tab = Tab.room
    /// 3D の用意ができた。起動画面のほうきが動きはじめる
    private(set) var isReady = false
    /// 起動画面が溶けはじめた。それまでは文字やボタンを出さない
    private(set) var hasEntered = false
    /// 溶けきった
    private(set) var isLaunchOver = false
    var sheet: Sheet?
    /// 記録を保存できなかった。画面に出ている内容は、まだ端末に残っていない
    var isSaveFailed = false

    @ObservationIgnored private var isActive = true
    @ObservationIgnored private let sound = SoundPlayer()
    @ObservationIgnored private let haptics = Haptics()
    @ObservationIgnored private var router: NotificationRouter?

    /// 記録を読めないときは投げる
    init(rooms: any RoomRepository, garages: any GarageRepository) throws {
        let clock = AppClock(), settings = SettingsStore()
        let roomStore = try RoomStore(repository: rooms, settings: settings, clock: clock)
        let garageStore = try GarageStore(repository: garages, settings: settings, clock: clock)
        let notifications = NotificationService(room: roomStore, garage: garageStore, settings: settings, clock: clock)
        let stage = RoomStage(layout: roomStore.layout, catKind: settings.cat)
        self.clock = clock
        self.settings = settings
        self.roomStore = roomStore
        self.garageStore = garageStore
        self.notifications = notifications
        widgets = WidgetUpdater(room: roomStore, garage: garageStore, settings: settings, clock: clock, kit: stage.kit)
        self.stage = stage
        onboarding = OnboardingViewModel(room: roomStore, settings: settings, notifications: notifications, stage: stage)
        room = RoomViewModel(room: roomStore, garage: garageStore, settings: settings, notifications: notifications, clock: clock, stage: stage)
        garage = GarageViewModel(garage: garageStore, settings: settings, notifications: notifications, clock: clock, stage: stage)
        cleaning = CleaningViewModel(room: roomStore, settings: settings, clock: clock, stage: stage, sound: sound)
        timeTravel = TimeTravelViewModel(clock: clock)
        remodel = RemodelViewModel(room: roomStore, settings: settings, stage: stage)
        screen = roomStore.hasRoom ? .room : .onboarding

        roomStore.onSaveFailed = { [weak self] in self?.isSaveFailed = true }
        garageStore.onSaveFailed = { [weak self] in self?.isSaveFailed = true }
        stage.dirtiness = { [roomStore] in roomStore.dirtiness(of: $0) }
        stage.hour = { [clock] in clock.hour }
        stage.beat = { [sound] in sound.beat }
        stage.onEvent = { [haptics, sound] in
            haptics.play($0)
            sound.play($0)
        }
        stage.onAssembled = { [weak self] in self?.onboarding.didAssemble() }
        stage.onReady = { [weak self] in self?.isReady = true }
        stage.onCleaned = { [weak self] in self?.didClean($0) }
        stage.trash = { [garage = garageStore] in
            let due = garage.dueToday + garage.dueTomorrow
            return Dictionary(uniqueKeysWithValues: garage.bins.map { bin in
                (bin.kind, GarageModel.State(fill: Float(garage.fill(bin.kind)), isBagged: garage.isBagged(bin.kind), isDue: due.contains(bin.kind)))
            })
        }
        stage.onCollected = { [weak self] in self?.garage.didCollect() }
        sound.isMuted = settings.isMuted

        onboarding.onFinish = { [weak self] in self?.show(.room) }
        room.onStartCleaning = { [weak self] in self?.startCleaning($0) }
        cleaning.onClose = { [weak self] in self?.endCleaning(message: $0) }
        timeTravel.onClose = { [weak self] in self?.showTab() }
        garage.onEditPickupDays = { [weak self] in self?.sheet = .pickupDays }
        router = NotificationRouter { [weak self] in self?.open($0) }
        keepWidgetsCurrent()

        stage.tracked = Set(roomStore.hasRoom ? roomStore.areas.map(\.kind) : AreaKind.allCases)
        if roomStore.hasRoom { stage.showLive() } else { stage.showBlueprint() }
    }

    /// 起動画面を溶かして、部屋を見せる
    func enter() {
        resumeCleaning()
        withAnimation(.easeInOut(duration: 0.45)) { hasEntered = true } completion: { self.isLaunchOver = true }
    }

    private func show(_ next: Screen) {
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) {
            if next == .room { room.showBase() }
            if next == .garage { garage.showBase() }
            screen = next
        }
    }

    func saveAgain() {
        Task {
            // 知らせが閉じきる前にまた失敗すると、次の知らせが出ない
            try? await Task.sleep(for: .seconds(0.5))
            roomStore.save()
            garageStore.save()
        }
    }

    // MARK: - シート

    var settingsModel: SettingsViewModel {
        SettingsViewModel(settings: settings, clock: clock) { [weak self] in self?.openTimeTravel() } onReset: { [weak self] in self?.resetAll() }
    }
    var awayModel: AwayViewModel { AwayViewModel(settings: settings, clock: clock) }
    var cleaningDaysModel: CleaningDaysViewModel { CleaningDaysViewModel(room: roomStore, settings: settings, notifications: notifications) }
    var pickupDaysModel: PickupDaysViewModel { PickupDaysViewModel(garage: garageStore, notifications: notifications) }

    // MARK: - タブ

    var showsTabs: Bool { screen == .room || screen == .garage }
    private func showTab() { show(tab == .room ? .room : .garage) }

    func select(_ next: Tab) {
        guard showsTabs, !stage.isBusy else { return }
        if next == tab {
            // 選んでいるタブをもう一度押すと、寄っていた所から戻る
            if tab == .room { room.tapOutside() } else { garage.leaveFocus() }
            return
        }
        room.leavePlan()
        tab = next
        stage.move(to: next == .room ? .overview : .garage, over: 0.4)
        showTab()
    }

    /// シートで曜日を変えたら、下のカードにもすぐ映す
    func sheetClosed() {
        if screen == .room { room.refresh() }
        if screen == .garage, !garage.isFocused { garage.showBase() }
    }

    // MARK: - 掃除

    private func startCleaning(_ kind: AreaKind) {
        guard !stage.isBusy else { return }
        room.leavePlan()
        cleaning.start(kind)
        show(.cleaning)
    }

    /// 掃除の途中でアプリが終了していたら、続きから始める
    private func resumeCleaning() {
        guard let session = roomStore.record?.session else { return }
        tab = .room
        cleaning.resume(session)
        screen = .cleaning
    }

    private func endCleaning(message: String?) {
        stage.move(to: .overview, over: 0.8)
        show(.room)
        if let message { room.say(message) }
    }

    private func didClean(_ kind: AreaKind) {
        if screen == .cleaning { cleaning.didClean() } else { room.didClean(kind) }
    }

    // MARK: - 模様替え

    func openRemodel() {
        guard screen == .room, !stage.isBusy else { return }
        clock.returnToNow()
        room.leavePlan()
        remodel.begin()
        show(.remodel)
    }

    func closeRemodel() {
        saveRemodel()
        remodel.end()
        stage.move(to: .overview, over: 0.7)
        show(.room)
        // 猫だけを替えたときは、記録が変わらない
        widgets.update()
    }

    private func saveRemodel() {
        remodel.save()
        stage.tracked = Set(roomStore.areas.map(\.kind))
    }

    // MARK: - 時間を進める

    func openTimeTravel() {
        guard showsTabs, !stage.isBusy else { return }
        sheet = nil
        room.leavePlan()
        stage.move(to: tab == .room ? .overview : .garage)
        timeTravel.begin()
        show(.timeTravel)
    }

    // MARK: - ウィジェット

    /// 通知の組み直しに続けて、ウィジェットに渡す写しも作り直す
    private func keepWidgetsCurrent() {
        widgets.isCalm = { [weak self] in
            guard let self else { return false }
            return isActive && isLaunchOver && showsTabs && sheet == nil && !stage.isBusy && !room.isWithCat
        }
        func followed(_ notify: @escaping () -> Void) -> () -> Void {
            { [widgets] in
                notify()
                widgets.update()
            }
        }
        roomStore.onChange = followed(roomStore.onChange)
        garageStore.onChange = followed(garageStore.onChange)
        settings.onChange = followed(settings.onChange)
        widgets.update()
    }

    // MARK: - アプリの出入り

    /// 開いたまま日付や締め切りをまたいでも、カードを今に合わせる
    func followClock() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            refreshCard()
        }
    }

    private func refreshCard() {
        if screen == .room { room.refresh() }
        if screen == .garage { garage.refresh() }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        isActive = phase == .active
        switch phase {
        case .active:
            refreshCard()
            widgets.update()
            if screen == .cleaning { cleaning.resumeSound() }
            Task { await notifications.refresh() }
        case .background:
            // 模様替えの途中でアプリを閉じても、ここまでの配置を残す
            if screen == .remodel { saveRemodel() }
        default: break
        }
    }

    /// ウィジェットから開いた
    func open(_ url: URL) {
        switch WidgetKind(url: url) {
        case .pickup: open(.garage(nil, nil))
        case .room: open(.room)
        case nil: break
        }
    }

    private func open(_ destination: NotificationRouter.Destination) {
        guard screen != .onboarding else { return }
        // 掃除のさなかに通知を開いても、掃除を止めない。押したボタンの記録だけは付ける
        if screen == .cleaning || roomStore.record?.session != nil || stage.garage.isCollecting {
            if case .garage(let action, let target) = destination { garage.perform(action, target, isShown: false) }
            return
        }
        sheet = nil
        if screen == .remodel { closeRemodel() }
        clock.returnToNow()
        room.leavePlan()
        switch destination {
        case .room:
            tab = .room
            stage.move(to: .overview)
            show(.room)
        case .garage(let action, let target):
            tab = .garage
            stage.move(to: .garage, over: 0.8)
            show(.garage)
            garage.perform(action, target, isShown: true)
        }
    }

    func resetAll() {
        sheet = nil
        tab = .room
        clock.returnToNow()
        roomStore.reset()
        garageStore.reset()
        settings.clearAways()
        remodel.reset()
        room.leavePlan()
        onboarding.begin()
        show(.onboarding)
    }

    // MARK: - 3D への操作

    func tap(at point: CGPoint) {
        if screen == .remodel { return remodel.tap(at: point) }
        if screen == .garage {
            if let kind = stage.bin(at: point) { garage.focus(kind) } else { garage.leaveFocus() }
            return
        }
        if stage.isInGarage { return }
        if screen == .room, room.isPlaying {
            stage.moveWand(to: point)
            return stage.releaseWand()
        }
        if screen != .onboarding, stage.petCat(at: point) {
            if screen == .room { room.meetCat() }
            return
        }
        if screen == .room, room.isWithCat { return room.leaveFocus() }
        if let kind = stage.area(at: point) { tap(kind) } else if screen == .room { room.tapOutside() }
    }

    /// 指で触れない人のための、同じ意味の操作
    func tapCat() {
        stage.petCat()
        room.meetCat()
    }

    func tap(_ kind: AreaKind) {
        switch screen {
        case .onboarding: onboarding.toggle(kind)
        case .room: room.focus(kind)
        default: break
        }
    }
}
