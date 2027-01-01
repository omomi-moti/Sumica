import RealityKit
import SwiftUI

/// 3D の部屋と、そこへの指の操作。どの操作をどの画面へ渡すかだけを決める
struct RoomSceneView: View {
    let app: AppViewModel
    @Binding var sidePanel: CGFloat
    private var stage: RoomStage { app.stage }
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum DragMode { case wipe, orbit, furniture, stroke, wand }
    @State private var dragMode: DragMode?
    /// 指が触れている間だけ true。操作が打ち切られると、`onEnded` を待たずに false に戻る
    @GestureState private var isDragging = false
    @State private var lastTranslation: CGSize = .zero
    @State private var zoomStart: Float?
    @State private var isTurning = false
    @State private var subscription: EventSubscription?
    @State private var detail = RenderDetail()

    var body: some View {
        GeometryReader { proxy in
            RealityView { content in
                content.camera = .virtual
                content.add(stage.root)
                subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                    stage.tick(Float(event.deltaTime))
                }
            }
            .background { RenderSurfaceFitter(size: proxy.size, detail: detail) }
            .overlay { touchLayer }
            .overlay { accessibilityLayer }
            .onChange(of: proxy.size, initial: true) { _, size in
                sidePanel = SidePanel.width(in: size)
                stage.setViewSize(size, sidePanel: sidePanel)
            }
        }
        .ignoresSafeArea()
        .task { await followHeat() }
    }

    /// 端末の熱さが変わるたびに、描く細かさを見直す
    private func followHeat() async {
        detail.update(for: ProcessInfo.processInfo.thermalState)
        for await _ in NotificationCenter.default.notifications(named: ProcessInfo.thermalStateDidChangeNotification) {
            detail.update(for: ProcessInfo.processInfo.thermalState)
        }
    }

    private var touchLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { app.tap(at: $0.location) })
            .gesture(drag)
            .simultaneousGesture(magnify)
            .simultaneousGesture(turn)
            .onChange(of: isDragging) { if !isDragging { endDrag(velocity: .zero) } }
            .accessibilityHidden(true)
    }

    /// 3D の中身は読み上げに乗らないので、区画や家具の位置に透明な要素を重ねる
    private var accessibilityLayer: some View {
        ZStack {
            if app.screen == .remodel { furnitureElements } else { areaElements }
        }
        .allowsHitTesting(false)
    }

    /// 家具は選んで、読み上げの操作で少しずつ動かせる
    @ViewBuilder private var furnitureElements: some View {
        let remodel = app.remodel
        let _ = stage.hud.restCount
        if remodel.tool == .furniture {
            ForEach(remodel.layout.items) { item in
                if let point = stage.point(of: item.id) {
                    Color.clear
                        .frame(width: 44, height: 44)
                        .accessibilityElement()
                        .accessibilityLabel(item.kind.name)
                        .accessibilityAddTraits(remodel.selectedItem == item.id ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { remodel.select(item.id) }
                        .accessibilityAction(named: Copy.directions.left) { remodel.nudge(item.id, [-0.2, 0]) }
                        .accessibilityAction(named: Copy.directions.right) { remodel.nudge(item.id, [0.2, 0]) }
                        .accessibilityAction(named: Copy.directions.back) { remodel.nudge(item.id, [0, -0.2]) }
                        .accessibilityAction(named: Copy.directions.front) { remodel.nudge(item.id, [0, 0.2]) }
                        .position(point)
                }
            }
        }
    }

    @ViewBuilder private var areaElements: some View {
        ForEach(AreaKind.allCases, id: \.self) { kind in
            if let point = stage.hud.anchors[kind], isReachable(kind) {
                Color.clear
                    .frame(width: 60, height: 60)
                    .accessibilityElement()
                    .accessibilityLabel(app.screen == .room ? Copy.areaLabel(kind, elapsed: app.room.lastCleaned(kind)) : kind.displayName)
                    .accessibilityAddTraits(isChosen(kind) ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { app.tap(kind) }
                    .position(point)
            }
        }
        if app.screen == .room, !app.room.isPlaying { CatElement(hud: stage.hud) { app.tapCat() } }
    }

    private func isChosen(_ kind: AreaKind) -> Bool { app.screen == .onboarding && app.onboarding.selection.contains(kind) }

    private func isReachable(_ kind: AreaKind) -> Bool {
        switch app.screen {
        // 文字が大きいときは画面の側に一覧が出るので、二重に読ませない
        case .onboarding: app.onboarding.step == .choosing && !typeSize.isAccessibilitySize
        case .room: stage.tracked.contains(kind)
        default: false
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                if dragMode == nil {
                    lastTranslation = .zero
                    if app.screen == .remodel, app.remodel.beginDrag(at: value.startLocation) {
                        dragMode = .furniture
                    } else if app.screen == .room, app.room.isPlaying {
                        dragMode = .wand
                    } else if app.screen == .room, app.room.isWithCat, stage.isCat(at: value.startLocation) {
                        dragMode = .stroke
                    } else if app.screen == .room, let kind = app.room.focusedKind, stage.beginWipe(kind, at: value.startLocation) {
                        dragMode = .wipe
                    } else {
                        dragMode = .orbit
                    }
                }
                switch dragMode {
                case .furniture:
                    if !isTurning { app.remodel.drag(to: value.location) }
                case .wipe:
                    stage.continueWipe(at: value.location)
                case .stroke:
                    stage.strokeCat(at: value.location)
                case .wand:
                    stage.moveWand(to: value.location)
                case .orbit where isTurning:
                    lastTranslation = value.translation
                case .orbit:
                    stage.orbit(by: CGSize(
                        width: value.translation.width - lastTranslation.width,
                        height: value.translation.height - lastTranslation.height
                    ))
                    lastTranslation = value.translation
                case nil: break
                }
            }
            .onEnded { endDrag(velocity: $0.velocity) }
    }

    private func endDrag(velocity: CGSize) {
        switch dragMode {
        case .furniture: app.remodel.endDrag()
        case .wipe: stage.endWipe()
        case .wand: stage.releaseWand()
        case .orbit: stage.endOrbit(velocity: velocity)
        case .stroke, nil: break
        }
        dragMode = nil
    }

    /// 選んだ家具を二本指でひねる
    private var turn: some Gesture {
        RotateGesture(minimumAngleDelta: .degrees(4))
            .onChanged { value in
                guard app.screen == .remodel else { return }
                if !isTurning { isTurning = app.remodel.beginTurn() }
                if isTurning { app.remodel.turn(by: -Float(value.rotation.radians)) }
            }
            .onEnded { _ in
                if isTurning { app.remodel.endTurn() }
                isTurning = false
            }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? stage.currentZoom
                zoomStart = start
                stage.setZoom(start / Float(value.magnification))
            }
            .onEnded { _ in zoomStart = nil }
    }
}

/// 猫に重ねる、読み上げの要素。位置は毎フレーム変わりうるので、部屋の画面ごと描き直さないよう分けておく
private struct CatElement: View {
    let hud: StageHUD
    let action: () -> Void

    var body: some View {
        if let point = hud.catAnchor {
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityElement()
                .accessibilityLabel(Copy.catLabel)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, action)
                .position(point)
        }
    }
}
