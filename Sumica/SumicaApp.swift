import SwiftUI

@main
struct SumicaApp: App {
    var body: some Scene {
        WindowGroup {
            // 単体テストの間は、3D も本物の記録も動かさない
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { LaunchedApp() }
        }
    }
}

/// 記録を開いて、アプリを始める。開けなければ、もう一度開くまで先へ進まない
private struct LaunchedApp: View {
    @State private var app = open()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        switch app {
        case .success(let app):
            RootView(app: app)
                .onChange(of: scenePhase) { _, phase in app.scenePhaseChanged(phase) }
                .onOpenURL { app.open($0) }
        case .failure: OpenFailedView { app = Self.open() }
        }
    }

    private static func open() -> Result<AppViewModel, any Error> {
        Result { try AppViewModel(rooms: SwiftDataRoomRepository(), garages: UserDefaultsGarageRepository()) }
    }
}
