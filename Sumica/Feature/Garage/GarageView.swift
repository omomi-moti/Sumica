import SwiftUI

struct GarageView: View {
    let model: GarageViewModel
    let app: AppViewModel

    var body: some View {
        ZStack {
            if model.showsLabels { labels.transition(.opacity) }
            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    GarageHeadline(model: model)
                        .opacity(model.isFocused ? 0 : 1)
                        .animation(.easeInOut(duration: 0.3), value: model.isFocused)
                    Spacer(minLength: 16)
                    if !model.isFocused { menu.transition(.opacity) }
                }
                Spacer()
                GarageCard(model: model).besideRoom().layoutPriority(1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var menu: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                RoundGlassButton(symbol: "slider.horizontal.3", label: Copy.settings) { app.sheet = .settings }
                RoundGlassButton(symbol: "calendar", label: Copy.pickupDays) { model.editPickupDays() }
            }
        }
    }

    /// 置き場の上の名札。次のごみの日が一目で分かる
    private var labels: some View {
        GeometryReader { _ in
            ForEach(model.kinds) { kind in
                if let point = app.stage.hud.bins[kind] {
                    Button { model.focus(kind) } label: { BinLabel(kind: kind, when: model.when(kind), isDue: model.isDue(kind)) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.label(kind))
                        .fixedSize()
                        .position(point)
                }
            }
        }
        // 名札どうしが重ならない大きさで止める。押せば下のカードに大きく出る
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .ignoresSafeArea()
    }
}

private struct BinLabel: View {
    let kind: TrashKind
    let when: String
    let isDue: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: kind.symbol).font(.system(size: 12, weight: .semibold))
            Text(when).font(.ui(13)).lineLimit(1)
        }
        .foregroundStyle(isDue ? Palette.ink.color : .primary)
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .background { if isDue { Capsule().fill(Palette.warmth.color) } }
        .glassEffect(.regular, in: .capsule)
        // 名札は小さく見せ、触れる範囲は 44pt を守る
        .padding(.vertical, 7)
        .contentShape(.rect)
    }
}

struct GarageHeadline: View {
    let model: GarageViewModel
    var showsViewing = true
    @Environment(\.ink) private var ink
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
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
                if showsViewing, let viewing = model.viewing { ReturnToNowButton(viewing: viewing) { model.returnToNow() } }
            }
            .foregroundStyle(ink)
        }
        .padding(.leading, 8)
        .padding(.top, 8)
    }
}
