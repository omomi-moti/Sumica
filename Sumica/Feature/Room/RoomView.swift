import SwiftUI

/// ふだんの画面。上に部屋の様子、下に今日の問い
struct RoomView: View {
    let model: RoomViewModel
    let app: AppViewModel

    var body: some View {
        ZStack {
            if model.isPlan {
                AreaLabels(hud: app.stage.hud, kinds: model.areaKinds) { kind in
                    Text(kind.displayName)
                        .font(.ui(13))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                }
                .transition(.opacity)
            } else if let kind = model.pinnedKind {
                AreaLabels(hud: app.stage.hud, kinds: [kind]) { _ in QuestionPin() }.transition(.opacity)
            }

            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    RoomHeadline(model: model)
                        // 寄っている間は部屋が画面の上まで来るので、文字を重ねない
                        .opacity(model.isFocused ? 0 : 1)
                        .animation(.easeInOut(duration: 0.3), value: model.isFocused)
                    Spacer(minLength: 16)
                    if !model.isFocused { menu.transition(.opacity) }
                }
                Spacer()
                if !model.isFocused {
                    RoundGlassButton(
                        symbol: model.isPlan ? "cube" : "square.split.bottomrightquarter",
                        label: model.isPlan ? Copy.showSolid : Copy.showPlan
                    ) { model.togglePlan() }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                RoomCard(model: model).besideRoom().layoutPriority(1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var menu: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                RoundGlassButton(symbol: "slider.horizontal.3", label: Copy.settings) { app.sheet = .settings }
                RoundGlassButton(symbol: "calendar", label: Copy.cleaningDays) { app.sheet = .cleaningDays }
                RoundGlassButton(symbol: "sofa", label: Copy.remodel) { app.openRemodel() }
            }
        }
    }
}

/// 部屋の様子を伝える見出し
struct RoomHeadline: View {
    let model: RoomViewModel
    var showsViewing = true
    @Environment(\.ink) private var ink
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 時刻で変わる言葉なので、1分ごとに選び直す
        TimelineView(.everyMinute) { _ in
            VStack(alignment: .leading, spacing: 5) {
                // 文字が大きいときは、挨拶より部屋の様子に場所を譲る
                if !typeSize.isAccessibilitySize { Text(model.greeting).font(.ui(15)) }
                Text(model.headline)
                    .font(.ui(24))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    .fixedSize(horizontal: false, vertical: true)
                    .sceneCaption()
                    .contentTransition(.opacity)
                if showsViewing, let viewing = model.viewing {
                    ReturnToNowButton(viewing: viewing) { model.returnToNow() }
                }
            }
            .foregroundStyle(ink)
        }
        .padding(.leading, 8)
        .padding(.top, 8)
    }
}

/// いま聞いている場所を指す印
private struct QuestionPin: View {
    @State private var isUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text("？")
            .font(.ui(18))
            .dynamicTypeSize(.large)
            .foregroundStyle(Palette.ink.color)
            .frame(width: 36, height: 36)
            .background(Palette.warmth.color, in: .circle)
            .overlay(alignment: .bottom) {
                Triangle().fill(Palette.warmth.color).frame(width: 12, height: 8).offset(y: 6)
            }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 6)
            .offset(y: isUp ? -20 : -14)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { isUp = true }
            }
    }
}

nonisolated private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
