import SwiftUI

/// ふだんの画面の下段。出すのは常に1枚だけ
struct RoomCard: View {
    let model: RoomViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            switch model.card {
            case .question: question
            case .suggestion(let kind, let index): suggestion(kind, index)
            case .later(let kind): later(kind)
            case .promise(let promise): promised(promise)
            case .message(let text, let canUndo): message(text, canUndo)
            case .away(let until): AwayCard(until: until) { model.endAway() }
            case .resting: resting
            case .focus(let kind): FocusCard(model: model, kind: kind)
            case .cat(let isPlaying): CatCard(model: model, isPlaying: isPlaying)
            }
        }
        .transition(.blurReplace.combined(with: .scale(0.96, anchor: .bottom)))
    }

    private func message(_ text: String, _ canUndo: Bool) -> some View {
        EdgeRow {
            Text(text).font(.ui(18)).fixedSize(horizontal: false, vertical: true)
        } trailing: {
            if canUndo { Button(Copy.undo) { model.undo() }.buttonStyle(QuietButtonStyle()) }
        }
        .cardSurface()
    }

    @ViewBuilder private var question: some View {
        if let kind = model.pinnedKind {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.question(for: kind)).font(.ui(20)).fixedSize(horizontal: false, vertical: true)
                ButtonRow {
                    Button(Copy.isTidy) { model.answerTidy() }.buttonStyle(WarmButtonStyle())
                    Button(Copy.isNotTidy) { model.answerNotTidy() }.buttonStyle(SoftButtonStyle())
                }
            }
            .cardSurface()
        }
    }

    private func suggestion(_ kind: AreaKind, _ index: Int) -> some View {
        let tasks = model.microTasks(for: kind)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.suggestion).font(.ui(14)).opacity(0.7)
                Text(tasks[index % tasks.count])
                    .font(.ui(20))
                    .fixedSize(horizontal: false, vertical: true)
                    .id(index)
                    .transition(.blurReplace)
            }
            Button(Copy.startCleaning) { model.startCleaning(kind) }.buttonStyle(WarmButtonStyle())
            EdgeRow {
                Button(Copy.another) { model.showAnother() }
            } trailing: {
                // 夜おそくて選べる時刻が残っていないときは、起きることをそのまま書く
                if model.cues.isEmpty {
                    Button(Copy.notToday) { model.skipToday(kind) }
                } else {
                    Button(Copy.later) { model.postpone(kind) }
                }
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.horizontal, 6)
            .padding(.vertical, -8)
        }
        .cardSurface()
    }

    private func later(_ kind: AreaKind) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.laterTitle).font(.ui(20))
                Text(model.isNotificationDenied ? Copy.laterDeniedNote : Copy.laterNote).font(.ui(14)).opacity(0.7).fixedSize(horizontal: false, vertical: true)
                if model.isNotificationDenied { SystemSettingsButton() }
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                ForEach(model.cues, id: \.self) { cue in
                    Button { model.promise(cue, for: kind) } label: {
                        VStack(spacing: 2) {
                            Text(Copy.cue(cue)).font(.ui(15))
                            Text(Copy.clock(cue.time)).font(.ui(13)).opacity(0.7)
                        }
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(SoftButtonStyle())
                }
            }
            Button(Copy.notToday) { model.skipToday(kind) }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.vertical, -8)
        }
        .cardSurface()
    }

    private func promised(_ promise: CleaningPromise) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.promiseLabel(promise)).font(.ui(14)).opacity(0.7)
                Text(promise.kind.displayName).font(.ui(20))
            }
            Button(Copy.startCleaning) { model.startCleaning(promise.kind) }.buttonStyle(WarmButtonStyle())
            Button(Copy.cancelPromise) { model.cancelPromise(promise) }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.vertical, -8)
        }
        .cardSurface()
    }

    @ViewBuilder private var resting: some View {
        if let promise = model.promise {
            ButtonRow(spacing: 14) {
                Text("\(Copy.clock(promise.cue.time)) \(promise.kind.displayName)").font(.ui(15)).fixedSize(horizontal: false, vertical: true)
                Button { model.startCleaning(promise.kind) } label: {
                    Text(Copy.startNow)
                        .font(.ui(14))
                        .foregroundStyle(Palette.ink.color)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 34)
                        .background(Palette.warmth.color, in: .capsule)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
        } else {
            Text(Copy.resting)
                .font(.ui(14))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(minHeight: 48)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
        }
    }
}

/// 区画に寄っているとき
private struct FocusCard: View {
    let model: RoomViewModel
    let kind: AreaKind
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isDusty = model.isDusty(kind)
        VStack(alignment: .leading, spacing: 14) {
            EdgeRow(alignment: .firstTextBaseline) {
                Text(kind.displayName).font(.ui(20))
            } trailing: {
                Text(Copy.lastCleaned(model.lastCleaned(kind))).font(.ui(13)).opacity(0.7)
            }
            Text(isDusty ? Copy.wipeHint : Copy.alreadyClean)
                .font(.ui(14))
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAction(named: Copy.markClean) { model.sweepFocused() }
            if model.wipeProgress > 0.01 {
                ProgressLine(value: model.wipeProgress)
            }
            ButtonRow {
                Button(Copy.startCleaning) { model.startCleaning(kind) }.buttonStyle(WarmButtonStyle())
                Button(Copy.back) { model.leaveFocus() }
                    .buttonStyle(SoftButtonStyle())
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 100)
            }
            if model.looksClean(kind) {
                Button(Copy.alreadyDirty) { model.markDirty(kind) }
                    .buttonStyle(QuietButtonStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, -8)
            }
        }
        .cardSurface()
        .animation(.snappy, value: model.wipeProgress > 0.01)
    }
}

/// 猫のそばにいるとき
private struct CatCard: View {
    let model: RoomViewModel
    let isPlaying: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isPlaying ? Copy.playTitle : Copy.petTitle).font(.ui(20))
                Text(!isPlaying ? Copy.petHint : reduceMotion ? Copy.calmPlayHint : Copy.playHint).font(.ui(14)).opacity(0.8)
            }
            .fixedSize(horizontal: false, vertical: true)
            ButtonRow {
                if isPlaying {
                    Button(Copy.putAway) { model.putWandAway() }.buttonStyle(SoftButtonStyle())
                } else {
                    Button(Copy.takeOutWand) { model.takeOutWand() }.buttonStyle(WarmButtonStyle())
                    Button(Copy.back) { model.leaveFocus() }
                        .buttonStyle(SoftButtonStyle())
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 100)
                }
            }
        }
        .cardSurface()
    }
}
