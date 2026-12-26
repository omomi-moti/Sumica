import SwiftUI

/// 場所ごとに、掃除の曜日を決める
struct CleaningDaysView: View {
    @State var model: CleaningDaysViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                SheetTitle(title: Copy.cleaningDays, note: Copy.cleaningDaysNote)
                ForEach(model.kinds, id: \.self) { kind in
                    VStack(alignment: .leading, spacing: 10) {
                        EdgeRow(alignment: .firstTextBaseline) {
                            Text(kind.displayName).font(.ui(18))
                        } trailing: {
                            Text(Copy.daysSummary(model.days(for: kind))).font(.ui(13)).foregroundStyle(Color.note)
                        }
                        WeekdayPicker(name: kind.displayName, selection: model.days(for: kind)) { model.toggle($0, for: kind) }
                    }
                }
                Divider()
                NotificationRow(
                    title: Copy.morningNotification, note: Copy.morningNotificationNote,
                    isOn: $model.isNotificationOn, time: $model.notificationTime
                )
                if model.isNotificationDenied { SystemSettingsButton() }
            }
            .padding(24)
            .padding(.top, 10)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
