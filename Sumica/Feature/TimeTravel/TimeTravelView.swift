import SwiftUI

/// 汚れ度が時刻だけから決まるので、未来の部屋をそのまま見られる
struct TimeTravelView: View {
    let model: TimeTravelViewModel
    let app: AppViewModel

    @State private var dragStart: Double?

    var body: some View {
        VStack {
            Group {
                if app.tab == .room {
                    RoomHeadline(model: app.room, showsViewing: false)
                } else {
                    GarageHeadline(model: app.garage, showsViewing: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            card.besideRoom().layoutPriority(1)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            EdgeRow(alignment: .firstTextBaseline) {
                Text(model.title).font(.ui(20)).contentTransition(.numericText())
            } trailing: {
                Text(model.now, format: .dateTime.month().day().hour().minute()).font(.ui(13)).monospacedDigit().opacity(0.7)
            }
            TimeRuler(days: model.days)
                // 1日の幅は変わらないので、隣の日とぶつからない大きさで止める
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let start = dragStart ?? model.days
                            dragStart = start
                            model.set(start - value.translation.width / TimeRuler.pointsPerDay)
                        }
                        .onEnded { value in
                            dragStart = nil
                            withAnimation(.easeOut(duration: 0.4)) {
                                model.set(model.days - value.velocity.width / TimeRuler.pointsPerDay * 0.12)
                            }
                        }
                )
                .sensoryFeedback(.selection, trigger: Int(model.days * 4))
                .accessibilityElement()
                .accessibilityLabel(Copy.timeTravel)
                .accessibilityValue(model.title)
                .accessibilityAdjustableAction { model.set(model.days + ($0 == .increment ? 1 : -1)) }
            ButtonRow {
                Button(Copy.returnToNow) { model.returnToNow() }.buttonStyle(SoftButtonStyle())
                Button(Copy.stayHere) { model.close() }.buttonStyle(WarmButtonStyle())
            }
        }
        .cardSurface()
    }
}

/// 横に流れる目盛り。中央の線がいまの位置
private struct TimeRuler: View, Animatable {
    static let pointsPerDay: CGFloat = 84

    var days: Double
    @ScaledMetric(relativeTo: .caption2) private var labelHeight: CGFloat = 18
    var animatableData: Double {
        get { days }
        set { days = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = size.width / 2
            for quarter in 0...Int(TimeTravelViewModel.limit * 4) {
                let day = Double(quarter) / 4
                let x = center + CGFloat(day - days) * Self.pointsPerDay
                guard x > -20, x < size.width + 20 else { continue }
                let isDay = quarter.isMultiple(of: 4)
                let fade = 1 - pow(abs(x - center) / center, 2)
                let height: CGFloat = isDay ? 22 : 11
                context.fill(
                    Path(roundedRect: CGRect(x: x - 1, y: 8, width: 2, height: height), cornerRadius: 1),
                    with: .color(.primary.opacity((isDay ? 0.75 : 0.3) * max(0, fade)))
                )
                if isDay {
                    context.draw(
                        Text(day == 0 ? Copy.rulerNow : Copy.rulerDay(Int(day))).font(.ui(11))
                            .foregroundStyle(.primary.opacity(0.65 * max(0, fade))),
                        at: CGPoint(x: x, y: 36 + labelHeight / 2)
                    )
                }
            }
            context.fill(
                Path(roundedRect: CGRect(x: center - 2, y: 0, width: 4, height: 34), cornerRadius: 2),
                with: .color(Palette.tomato.color)
            )
        }
        .frame(height: 40 + labelHeight)
    }
}
