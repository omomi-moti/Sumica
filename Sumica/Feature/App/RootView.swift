import SwiftUI

struct RootView: View {
    @Bindable var app: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sidePanel: CGFloat = 0

    var body: some View {
        // 見出しが載るあたりの空の色から、読める文字色を選ぶ
        let sky = app.stage.hud.sky, label = sky.top.mixed(sky.bottom, 0.12).label, isDark = label == Palette.pureWhite
        ZStack {
            // 空は 3D の中に描く（`Backdrop`）。ここは、画面を回す間に端がのぞいたときの地の色
            sky.top.mixed(sky.bottom, 0.5).color.ignoresSafeArea()
            RoomSceneView(app: app, sidePanel: $sidePanel)
            // タブバーは画面と一緒に作り直さない。切り替えのたびに点滅してしまう
            ZStack {
                switch app.screen {
                case .onboarding: OnboardingView(model: app.onboarding, hud: app.stage.hud).transition(.opacity)
                case .room: RoomView(model: app.room, app: app).transition(.opacity)
                case .garage: GarageView(model: app.garage, app: app).transition(.opacity)
                case .cleaning: CleaningView(model: app.cleaning).transition(.opacity)
                case .timeTravel: TimeTravelView(model: app.timeTravel, app: app).transition(.opacity)
                case .remodel: RemodelView(model: app.remodel, hud: app.stage.hud) { app.closeRemodel() }.transition(.opacity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if app.showsTabs { TabBar(app: app).besideRoom().padding(.horizontal, 14).padding(.bottom, 2).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .opacity(app.hasEntered ? 1 : 0)
            .allowsHitTesting(app.hasEntered)

            if !app.isLaunchOver {
                LaunchView(isReady: app.isReady) { app.enter() }
                    .opacity(app.hasEntered ? 0 : 1)
                    .allowsHitTesting(!app.hasEntered)
            }
        }
        .environment(\.ink, label.color)
        .environment(\.sidePanel, sidePanel)
        // 部屋の上のガラスとステータスバーは、空の明るさに合わせる。
        // 起動画面は黄色なので、入りきるまでは明るい側にする（始まりの1枚は Info.plist の UIStatusBarStyle で決まる）
        .preferredColorScheme(app.hasEntered && isDark ? .dark : .light)
        .sheet(item: $app.sheet, onDismiss: { app.sheetClosed() }) { sheet in
            Group {
                switch sheet {
                case .settings: SettingsView(model: app.settingsModel) { app.sheet = $0 }
                case .cleaningDays: CleaningDaysView(model: app.cleaningDaysModel)
                case .pickupDays: PickupDaysView(model: app.pickupDaysModel)
                case .away: AwayView(model: app.awayModel)
                }
            }
            // シートを開いている間は、後ろの画面からは知らせを出せない
            .saveFailedAlert(app, isPresented: $app.isSaveFailed)
            .followsSystemAppearance()
            // 低いシートは標準だと透ける。夜の部屋に明るいシートを重ねると灰色に濁って字が読みにくいので、地を敷く
            .presentationBackground(Color(uiColor: .systemBackground))
        }
        .saveFailedAlert(app, isPresented: Binding { app.isSaveFailed && app.sheet == nil } set: { app.isSaveFailed = $0 })
        .task { await app.followClock() }
        .onChange(of: reduceMotion, initial: true) { _, value in app.stage.reduceMotion = value }
    }
}

private extension View {
    func saveFailedAlert(_ app: AppViewModel, isPresented: Binding<Bool>) -> some View {
        alert(Copy.saveFailed, isPresented: isPresented) {
            Button(Copy.saveAgain) { app.saveAgain() }
            Button(Copy.close, role: .cancel) {}
        } message: {
            Text(Copy.saveFailedNote)
        }
    }
}
