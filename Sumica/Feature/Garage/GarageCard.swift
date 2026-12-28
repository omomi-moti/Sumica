import SwiftUI

/// ガレージの下段。部屋と同じく、出すのは常に1枚だけ
struct GarageCard: View {
    let model: GarageViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            switch model.card {
            case .setUp: setUp
            case .eve(let kinds): eve(kinds)
            case .ready(let kinds): ready(kinds)
            case .today(let kinds): today(kinds)
            case .late(let kinds): late(kinds)
            case .missed(let kinds, let date): missed(kinds, date)
            case .askNotice: askNotice
            case .away(let until): AwayCard(until: until) { model.endAway() }
            case .quiet: quiet
            case .truck: EmptyView()
            case .message(let text, let note, let canUndo): message(text, note, canUndo)
            case .focus(let kind): focus(kind)
            }
        }
        .transition(.blurReplace.combined(with: .scale(0.96, anchor: .bottom)))
    }

    private func words(_ title: String, _ notes: String?...) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.ui(20)).fixedSize(horizontal: false, vertical: true)
            ForEach(notes.compactMap(\.self), id: \.self) { note in
                Text(note).font(.ui(14)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var setUp: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.setPickupTitle, Copy.setPickupNote)
            Button(Copy.setPickup) { model.editPickupDays() }.buttonStyle(WarmButtonStyle())
        }
        .cardSurface()
    }

    private func eve(_ kinds: [TrashKind]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.eveTitle, Copy.eveNote, model.rareNext(kinds, after: model.now.addingTimeInterval(86_400)), kinds.count > 1 ? Copy.onlyOne : nil)
            Button(Copy.bagged) { model.bag(kinds) }.buttonStyle(WarmButtonStyle())
        }
        .cardSurface()
    }

    private func ready(_ kinds: [TrashKind]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            words(Copy.readyTitle, Copy.readyNote(model.deadline))
            // 前の日の夜から出せる所に住んでいることもある
            EdgeRow {
                Button(Copy.takenOut) { model.takeOut(kinds) }
            } trailing: {
                Button(Copy.notBaggedYet) { model.unbag(kinds) }
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.bottom, -8)
        }
        .cardSurface()
    }

    private func today(_ kinds: [TrashKind]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.todayTitle(model.deadline), Copy.todayNote(isBagged: model.isBagged(kinds)), model.rareNext(kinds, after: model.now), kinds.count > 1 ? Copy.onlyOne : nil)
            Button(Copy.takenOut) { model.takeOut(kinds) }.buttonStyle(WarmButtonStyle())
        }
        .cardSurface()
    }

    private func late(_ kinds: [TrashKind]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.lateTitle(kinds), kinds.count > 1 ? Copy.onlyOne : Copy.lateNote(model.soonest(kinds)))
            ButtonRow {
                Button(Copy.takenOut) { model.takeOut(kinds) }.buttonStyle(WarmButtonStyle())
                Button(Copy.notTaken) { model.skip(kinds) }.buttonStyle(SoftButtonStyle())
            }
        }
        .cardSurface()
    }

    private func missed(_ kinds: [TrashKind], _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.missedTitle(kinds, date), kinds.count > 1 ? Copy.onlyOne : nil)
            ButtonRow {
                Button(Copy.takenOut) { model.takeOut(kinds, for: date) }.buttonStyle(WarmButtonStyle())
                Button(Copy.notTakenOut) { model.skip(kinds, for: date) }.buttonStyle(SoftButtonStyle())
            }
        }
        .cardSurface()
    }

    private var askNotice: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(Copy.askPickupTitle, Copy.askPickupNote)
            ButtonRow {
                Button(Copy.allow) { model.chooseNotice(true) }.buttonStyle(WarmButtonStyle())
                Button(Copy.notNow) { model.chooseNotice(false) }.buttonStyle(SoftButtonStyle())
            }
        }
        .cardSurface()
    }

    private var quiet: some View {
        let week = model.week
        let hasPickup = week.contains { !$0.kinds.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            Text(hasPickup ? Copy.garageQuiet : Copy.garageNoPickup).font(.ui(14)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            if hasPickup { if typeSize.isAccessibilitySize { list(week) } else { row(week) } }
            Text(Copy.garageHint).font(.ui(13)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
        }
        .cardSurface()
    }

    /// 曜日を選ぶ画面と同じく、色が付くのはごみの日
    private func row(_ week: [GarageViewModel.Day]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(week) { day in
                VStack(spacing: 7) {
                    Text(day.isToday ? Copy.today : day.name)
                        .font(.ui(13))
                        .foregroundStyle(day.kinds.isEmpty ? .primary : Palette.ink.color)
                        .frame(minWidth: 28, minHeight: 28)
                        .background { if !day.kinds.isEmpty { Circle().fill(Palette.warmth.color) } }
                    ForEach(day.kinds) { Image(systemName: $0.symbol).font(.system(size: 14)).foregroundStyle($0.color.color).frame(height: 18) }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.kinds.isEmpty ? "\(day.name)曜日" : "\(day.name)曜日、\(Copy.names(day.kinds))")
            }
        }
    }

    /// 7日を横に並べられない大きさのとき。ごみの日だけを1行ずつ書く
    private func list(_ week: [GarageViewModel.Day]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(week.filter { !$0.kinds.isEmpty }) { day in
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.isToday ? Copy.today : "\(day.name)曜日").font(.ui(18))
                    Text(Copy.names(day.kinds)).font(.ui(14)).opacity(0.75)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func message(_ text: String, _ note: String?, _ canUndo: Bool) -> some View {
        EdgeRow {
            words(text, note)
        } trailing: {
            if canUndo { Button(Copy.undo) { model.undo() }.buttonStyle(QuietButtonStyle()) }
        }
        .cardSurface()
    }

    private func focus(_ kind: TrashKind) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            EdgeRow(alignment: .firstTextBaseline) {
                Text(Copy.trash(kind)).font(.ui(20))
            } trailing: {
                Text(model.lastTaken(kind)).font(.ui(13)).opacity(0.75)
            }
            VStack(alignment: .leading, spacing: 8) {
                ProgressLine(value: min(1, model.fill(kind)))
                EdgeRow {
                    Text(Copy.fill(model.fill(kind)))
                } trailing: {
                    if let next = model.nextLabel(kind) { Text(next) }
                }
                .font(.ui(14))
                .opacity(0.8)
            }
            ButtonRow {
                if model.canBag(kind) {
                    Button(Copy.bagged) { model.bag([kind]) }.buttonStyle(WarmButtonStyle())
                    Button(Copy.takenOut) { model.takeOut([kind]) }.buttonStyle(SoftButtonStyle())
                } else {
                    Button(Copy.takenOut) { model.takeOut([kind]) }.buttonStyle(WarmButtonStyle())
                }
                if !model.canBag(kind), let correction = model.correction(kind) {
                    Button(correction == .full ? Copy.alreadyFull : Copy.stillRoom) { model.correct(kind, correction) }.buttonStyle(SoftButtonStyle())
                }
            }
            EdgeRow {
                Button(Copy.back) { model.leaveFocus() }
            } trailing: {
                Button(model.hasPickup(kind) ? Copy.changePickup : Copy.setPickup) { model.editPickupDays() }
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.vertical, -8)
        }
        .cardSurface()
    }
}

extension TrashKind {
    var symbol: String {
        switch self {
        case .burnable: "flame.fill"
        case .plastic: "takeoutbag.and.cup.and.straw.fill"
        case .bottles: "waterbottle.fill"
        case .paper: "newspaper.fill"
        case .nonBurnable: "frying.pan.fill"
        }
    }
}
