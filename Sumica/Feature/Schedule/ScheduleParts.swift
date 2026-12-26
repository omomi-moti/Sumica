import SwiftUI
import UIKit

// 掃除の曜日とごみの日で、同じ形の部品を使う

struct SheetTitle: View {
    let title: String
    var note: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.ui(24)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .opacity(0.6)
                .accessibilityLabel(Copy.close)
                .padding(.vertical, -8)
                .padding(.trailing, -12)
            }
            if let note { Text(note).font(.ui(14)).foregroundStyle(Color.note).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// 月曜から並ぶ7つのボタン。いくつでも選べる
struct WeekdayPicker: View {
    let name: String
    let selection: Set<Int>
    let toggle: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // 文字が大きいときは7つを1段に収めず、4つずつ折り返す
            if typeSize.isAccessibilitySize {
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 4), spacing: 6) { days }
            } else {
                HStack(spacing: 4) { days }
            }
        }
        .animation(.snappy(duration: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var days: some View {
        ForEach(Copy.weekOrder, id: \.self) { day in
            let isOn = selection.contains(day)
            Button { toggle(day) } label: {
                Text(Copy.weekday(day))
                    .font(.ui(16))
                    .foregroundStyle(isOn ? Palette.ink.color : .primary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(isOn ? AnyShapeStyle(Palette.warmth.color) : AnyShapeStyle(Color.softFill), in: .rect(cornerRadius: 15))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name)、\(Copy.weekdayLabel(day))")
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
}

/// 名前と日時。文字が大きいときは、名前が1文字ずつ折り返さないように縦に積む
struct DateRow: View {
    let title: String
    @Binding var selection: Date
    var from: Date?
    let components: DatePickerComponents
    var font = Font.ui(18)

    var body: some View {
        EdgeRow {
            // 読み上げは日時の側に任せ、同じ名前を2度読ませない
            Text(title).font(font).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
        } trailing: {
            Group {
                if let from {
                    DatePicker(title, selection: $selection, in: from..., displayedComponents: components)
                } else {
                    DatePicker(title, selection: $selection, displayedComponents: components)
                }
            }
            .labelsHidden()
        }
    }
}

/// 通知の入り切りと時刻
struct NotificationRow: View {
    let title: String
    let note: String
    @Binding var isOn: Bool
    @Binding var time: Date
    var warning: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.ui(18))
                    Text(note).font(.ui(13)).foregroundStyle(Color.note).fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Palette.teal.color)
            if isOn {
                DateRow(title: Copy.notificationTime, selection: $time, components: .hourAndMinute, font: .ui(15))
                if let warning { Text(warning).font(.ui(13)).foregroundStyle(Palette.alert) }
            }
        }
        .animation(.snappy, value: isOn)
    }
}

/// 通知を断ったあとは、アプリの中からは許可できない
struct SystemSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        } label: {
            // 高さはラベルの側に付ける。ボタンの外に付けても、押せる範囲は広がらない
            Label(Copy.openSystemSettings, systemImage: "arrow.up.forward.app")
                .font(.ui(14))
                .foregroundStyle(Palette.link)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
