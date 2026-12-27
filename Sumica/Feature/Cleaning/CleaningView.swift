import SwiftUI

/// 掃除中の画面。端末を置いて離れて見ることが多いので、文字は少なく大きく。押すのは「終わった」だけ
struct CleaningView: View {
    let model: CleaningViewModel

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            Group {
                switch model.phase {
                case .cleaning: cleaning
                // 仕上げの間は、部屋だけを見せる
                case .finishing: EmptyView()
                case .done(let minutes): done(minutes)
                }
            }
            .transition(.blurReplace.combined(with: .move(edge: .bottom)))
            .besideRoom()
            .layoutPriority(1)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private var cleaning: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Copy.cleaning(model.kind)).font(.ui(24))
                    Text(model.isRoomClean ? Copy.roomIsClean : Copy.cleaningNote).font(.ui(14)).opacity(0.7).contentTransition(.opacity)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { model.toggleMuted() } label: {
                    Image(systemName: model.isMuted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 16))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isMuted ? Copy.unmute : Copy.mute)
                .accessibilityShowsLargeContentViewer {
                    Label(model.isMuted ? Copy.unmute : Copy.mute, systemImage: model.isMuted ? "speaker.slash" : "speaker.wave.2")
                }
                .padding(.top, -8)
                .padding(.trailing, -8)
            }
            HStack(spacing: 12) {
                InstrumentMeter(count: model.instruments, secondsPerBeat: model.mood.secondsPerBeat)
                Spacer()
                Text(model.startedAt, style: .timer).font(.ui(20)).monospacedDigit().contentTransition(.numericText())
            }
            Button { model.finish() } label: {
                Text(Copy.finish).font(.ui(24)).frame(minHeight: 76)
            }
            .buttonStyle(WarmButtonStyle())
            Button(Copy.quit) { model.quit() }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.vertical, -8)
        }
        .cardSurface()
    }

    private func done(_ minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.isComparing ? Copy.comparing : Copy.done(model.kind))
                    .font(.ui(22))
                    .fixedSize(horizontal: false, vertical: true)
                Text(Copy.doneNote(minutes: minutes)).font(.ui(14)).opacity(0.7).fixedSize(horizontal: false, vertical: true)
            }
            Text(Copy.compare)
                .font(.ui(16))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(model.isComparing ? Color.primary.opacity(0.3) : .softFill, in: .rect(cornerRadius: 27))
                .contentShape(.rect(cornerRadius: 27))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in model.compare(true) }
                        .onEnded { _ in model.compare(false) }
                )
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { model.compare(!model.isComparing) }
            Button(Copy.close) { model.close() }.buttonStyle(WarmButtonStyle())
            Button(Copy.undoRecord) { model.undo() }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.vertical, -8)
        }
        .cardSurface()
    }
}

/// 鳴っている楽器の数。音を消していても、増えていくのが分かる
private struct InstrumentMeter: View {
    let count: Int, secondsPerBeat: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let beat = context.date.timeIntervalSinceReferenceDate / secondsPerBeat
            HStack(alignment: .center, spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    let isOn = index < count
                    let swing = reduceMotion ? 0.6 : 0.5 + 0.5 * abs(sin(.pi * (beat * (index.isMultiple(of: 2) ? 0.5 : 1) + Double(index) * 0.23)))
                    Capsule()
                        .fill(isOn ? AnyShapeStyle(Palette.warmth.color) : AnyShapeStyle(.primary.opacity(0.2)))
                        .frame(width: 6, height: isOn ? 26 * swing : 6)
                }
            }
            .frame(height: 26)
        }
        .accessibilityElement()
        .accessibilityLabel(Copy.instruments(count))
    }
}
