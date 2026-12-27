import SwiftUI

/// 2つ答えるだけで始まる。床の図面で場所を選び、最後に掃除した時期を答える
struct OnboardingView: View {
    let model: OnboardingViewModel
    let hud: StageHUD
    @Environment(\.ink) private var ink
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            switch model.step {
            case .choosing, .lastCleaned: questions.transition(.opacity)
            case .assembling: Color.clear.allowsHitTesting(false)
            case .askingNotification: notification.transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.2), value: model.step)
    }

    private var isChoosing: Bool { model.step == .choosing }
    /// 文字が大きいと図面の区画に名前が収まらないので、名札の代わりに一覧で選ぶ
    private var usesList: Bool { typeSize.isAccessibilitySize }

    private var questions: some View {
        ZStack {
            AreaLabels(hud: hud, kinds: usesList ? [] : AreaKind.allCases) { kind in
                let isOn = model.selection.contains(kind)
                HStack(spacing: 5) {
                    if isChoosing {
                        Image(systemName: isOn ? "checkmark" : "plus")
                            .font(.caption.bold())
                            .contentTransition(.symbolEffect(.replace))
                    }
                    Text(kind.displayName).font(.ui(16))
                }
                .foregroundStyle(isOn ? Palette.tile(for: kind).labelColor : Palette.ink.color.opacity(0.8))
                .animation(.snappy, value: isOn)
            }

            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text(isChoosing ? Copy.chooseTitle : Copy.lastCleanedTitle).font(.ui(24))
                    Text(isChoosing ? (model.isKeepingLast ? Copy.keepLast : Copy.chooseNote) : Copy.lastCleanedNote)
                        .font(.ui(15))
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.2), value: model.isKeepingLast)
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(ink)
                .sceneCaption()
                .multilineTextAlignment(.center)
                .id(isChoosing)
                .transition(.blurReplace)
                .padding(.top, typeSize.isAccessibilitySize ? 8 : 34)

                Spacer(minLength: 12)
                if usesList, isChoosing { list.layoutPriority(1).padding(.bottom, 12) }

                Group {
                    if isChoosing {
                        Button(Copy.next) { model.confirmSelection() }.buttonStyle(WarmButtonStyle())
                    } else {
                        GlassEffectContainer(spacing: 10) {
                            ButtonRow {
                                ForEach(LastCleaned.allCases, id: \.self) { answer in
                                    Button(Copy.lastCleaned(answer)) { model.answer(answer) }.buttonStyle(GlassButtonStyle())
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 480)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .besideRoom()
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(AreaKind.allCases, id: \.self) { kind in
                let isOn = model.selection.contains(kind)
                Button { model.toggle(kind) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        Text(kind.displayName).multilineTextAlignment(.leading)
                    }
                    .font(.ui(18))
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .cardSurface()
    }

    /// 組み上がったあとに、何のための通知かを伝えてから許可を求める
    private var notification: some View {
        VStack {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Copy.askNotificationTitle(model.notificationTime)).font(.ui(20))
                    Text(Copy.askNotificationNote).font(.ui(14)).opacity(0.7)
                }
                .fixedSize(horizontal: false, vertical: true)
                ButtonRow {
                    Button(Copy.allow) { model.finish(wantsNotification: true) }.buttonStyle(WarmButtonStyle())
                    Button(Copy.notNow) { model.finish(wantsNotification: false) }.buttonStyle(SoftButtonStyle())
                }
            }
            .cardSurface()
            .besideRoom()
            .layoutPriority(1)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }
}
