import SwiftUI

/// ごみの種類ごとに、収集の曜日を決める
struct PickupDaysView: View {
    @State var model: PickupDaysViewModel
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 26

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SheetTitle(title: Copy.pickupDays, note: Copy.pickupDaysNote)
                ForEach(TrashKind.allCases) { row($0) }
                Divider()
                ClosureEditor(model: model)
                Divider()
                DateRow(title: Copy.deadline, selection: $model.deadline, components: .hourAndMinute)
                NotificationRow(title: Copy.eveNotification, note: Copy.eveNotificationNote, isOn: $model.isEveOn, time: $model.eveTime)
                NotificationRow(
                    title: Copy.pickupNotification, note: Copy.pickupNotificationNote, isOn: $model.isMorningOn, time: $model.morningTime,
                    warning: model.isMorningTooLate ? Copy.afterDeadline : nil
                )
                if model.isNotificationDenied { SystemSettingsButton() }
            }
            .padding(24)
            .padding(.top, 10)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ kind: TrashKind) -> some View {
        let bin = model.bin(kind)
        return VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding { bin != nil } set: { model.setUsed(kind, $0) }) {
                Label { Text(Copy.trash(kind)).font(.ui(18)) } icon: {
                    Image(systemName: kind.symbol).foregroundStyle(kind.color.color).frame(minWidth: iconWidth)
                }
            }
            .tint(Palette.teal.color)
            if let bin {
                WeekdayPicker(name: Copy.trash(kind), selection: bin.weekdays) { model.toggle($0, for: kind) }
                if !bin.weekdays.isEmpty {
                    EdgeRow {
                        Text(Copy.whichWeek).font(.ui(15))
                    } trailing: {
                        Picker(Copy.whichWeek, selection: Binding { bin.weeks } set: { model.setWeeks($0, for: kind) }) {
                            ForEach(Copy.weekChoices, id: \.self) { Text(Copy.weeks($0)).tag($0) }
                        }
                        .labelsHidden()
                        .tint(.primary)
                    }
                    .frame(minHeight: 44)
                }
            }
        }
        .animation(.snappy, value: bin?.weekdays.isEmpty)
        .animation(.snappy, value: bin == nil)
    }
}

/// 年末年始など、収集がない期間
private struct ClosureEditor: View {
    let model: PickupDaysViewModel
    @State private var draft: (first: Date, last: Date)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.closures).font(.ui(18))
                Text(Copy.closuresNote).font(.ui(13)).foregroundStyle(Color.note).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.closures, id: \.from) { closure in
                HStack {
                    Text(Copy.closure(closure)).font(.ui(16))
                    Spacer()
                    Button { model.removeClosure(closure) } label: {
                        Image(systemName: "minus.circle").font(.system(size: 18)).frame(width: 44, height: 44).contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.alert)
                    .accessibilityLabel(Copy.removeClosure(closure))
                }
            }
            if let draft {
                DateRow(
                    title: Copy.closureFirst, selection: Binding { draft.first } set: { self.draft = ($0, max($0, draft.last)) },
                    components: .date, font: .ui(15)
                )
                DateRow(
                    title: Copy.closureLast, selection: Binding { draft.last } set: { self.draft?.last = $0 }, from: draft.first,
                    components: .date, font: .ui(15)
                )
                ButtonRow {
                    Button(Copy.addClosure) {
                        model.addClosure(from: draft.first, to: draft.last)
                        self.draft = nil
                    }
                    .buttonStyle(WarmButtonStyle())
                    Button(Copy.cancel) { self.draft = nil }.buttonStyle(SoftButtonStyle())
                }
            } else {
                Button(Copy.newClosure) { draft = PickupDaysViewModel.suggestedClosure(now: Date(), calendar: .current) }.buttonStyle(SoftButtonStyle())
            }
        }
        .animation(.snappy, value: draft == nil)
        .animation(.snappy, value: model.closures)
    }
}
