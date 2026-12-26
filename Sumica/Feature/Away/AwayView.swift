import SwiftUI

/// 「◯日まで休む」を決める
struct AwayView: View {
    @State var model: AwayViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SheetTitle(title: Copy.away, note: Copy.awayNote)
                DateRow(title: Copy.awayLastDay, selection: $model.lastDay, from: model.today, components: .date)
                VStack(spacing: 4) {
                    Button(model.isAway ? Copy.changeAway : Copy.startAway) {
                        model.start()
                        dismiss()
                    }
                    .buttonStyle(WarmButtonStyle())
                    if model.isAway {
                        Button(Copy.endAway) {
                            model.end()
                            dismiss()
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                }
            }
            .padding(24)
            .padding(.top, 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(340), .large])
        .presentationDragIndicator(.visible)
    }
}

/// 休んでいる間、部屋とガレージの下段に出す
struct AwayCard: View {
    let until: Date
    let onEnd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.awayTitle(until)).font(.ui(20)).fixedSize(horizontal: false, vertical: true)
                Text(Copy.awayCardNote).font(.ui(14)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            }
            Button(Copy.endAway, action: onEnd).buttonStyle(SoftButtonStyle())
        }
        .cardSurface()
    }
}
