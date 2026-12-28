import SwiftUI
import WidgetKit

/// 次に出すごみと、あと何日か
struct PickupWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.pickup.rawValue, provider: PickupProvider()) { PickupView(entry: $0) }
            .configurationDisplayName(Copy.pickupWidget)
            .description(Copy.pickupWidgetNote)
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PickupEntry: TimelineEntry {
    let date: Date
    let pickups: [ComingPickup]
    var hasPickupDays = true
}

struct PickupProvider: TimelineProvider {
    /// 先の分をまとめて渡しておく。次に作り直すのは、使い切ったときか、アプリで記録が変わったとき
    private static let days = 7

    func placeholder(in context: Context) -> PickupEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PickupEntry) -> Void) {
        completion(context.isPreview ? .sample : entry(at: .now, WidgetFolder.shared?.snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PickupEntry>) -> Void) {
        let snapshot = WidgetFolder.shared?.snapshot, now = Date.now
        let turns = snapshot.map { $0.pickups(calendar: .current).turningPoints(deadline: $0.deadline, from: now, days: Self.days) } ?? []
        completion(Timeline(entries: ([now] + turns).map { entry(at: $0, snapshot) }, policy: .atEnd))
    }

    private func entry(at date: Date, _ snapshot: WidgetSnapshot?) -> PickupEntry {
        guard let snapshot else { return PickupEntry(date: date, pickups: [], hasPickupDays: false) }
        return PickupEntry(
            date: date, pickups: snapshot.pickups(calendar: .current).coming(snapshot.bins, deadline: snapshot.deadline, now: date),
            hasPickupDays: snapshot.bins.contains { !$0.weekdays.isEmpty }
        )
    }
}

extension PickupEntry {
    /// ウィジェットを選ぶ画面に出す見本
    static var sample: PickupEntry {
        let now = Date.now
        let pickups = [(TrashKind.burnable, 1), (.plastic, 3), (.bottles, 6)].map { kind, days in
            ComingPickup(kind: kind, date: now.addingTimeInterval(Double(days) * 86_400), daysLeft: days)
        }
        return PickupEntry(date: now, pickups: pickups)
    }
}

private struct PickupView: View {
    let entry: PickupEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    /// 明日までに出すものがあるときは、アプリの主役の色に替える
    private var isNear: Bool { entry.pickups.first.map { $0.daysLeft <= 1 } ?? false }
    private var ink: Color { isNear || scheme == .light ? Palette.ink.color : Palette.white.color }

    var body: some View {
        Group {
            if entry.pickups.isEmpty {
                Text(entry.hasPickupDays ? Copy.garageNoPickup : Copy.garageEmpty)
                    .font(.ui(17)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if family == .systemSmall {
                small
            } else {
                medium
            }
        }
        .foregroundStyle(ink)
        .widgetURL(WidgetKind.pickup.url)
        .containerBackground(for: .widget) {
            if isNear { Rectangle().fill(Palette.warmth.color.gradient) } else { scheme == .light ? Palette.clean.color : Palette.ink.color }
        }
    }

    /// いちばん近い日に出すもの。同じ日に重なることもある
    private var nearest: [ComingPickup] { entry.pickups.filter { $0.date == entry.pickups[0].date } }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 同じ日に3種類以上が重なっても、絵は2つまで。種類の数は文字で伝える
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(nearest.prefix(2)) { TrashFigure(kind: $0.kind) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(Copy.daysLeft(nearest[0].daysLeft)).font(.title.weight(.bold)).lineLimit(1).widgetAccentable()
            Text(Copy.names(nearest.map(\.kind))).font(.ui(13)).lineLimit(1)
        }
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    /// ガレージのように、近い順に左から並べる
    private var medium: some View {
        HStack(spacing: 10) {
            ForEach(entry.pickups.prefix(3)) { pickup in
                VStack(spacing: 0) {
                    TrashFigure(kind: pickup.kind).frame(maxHeight: .infinity)
                    Text(Copy.daysLeft(pickup.daysLeft)).font(.ui(20)).padding(.top, 6).widgetAccentable()
                    Text(Copy.shortTrash(pickup.kind)).font(.ui(12))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// ガレージに置いてある入れ物。ウィジェットでは 3D を描けないので、書き出しておいた絵を使う（`TrashArtTests`）
private struct TrashFigure: View {
    let kind: TrashKind

    var body: some View {
        Image("trash-\(kind.rawValue)")
            .resizable()
            // 色を抜く表示でも、何のごみかが色で分かるようにする
            .widgetAccentedRenderingMode(.fullColor)
            .scaledToFit()
            .background(alignment: .bottom) {
                // 足元の影。地から浮いて見えないようにする
                Ellipse().fill(Palette.ink.color.opacity(0.22)).frame(height: 14).blur(radius: 5).padding(.horizontal, 6).offset(y: 3)
            }
            .accessibilityHidden(true)
    }
}

#Preview("小", as: .systemSmall) { PickupWidget() } timeline: { PickupEntry.sample }
#Preview("中", as: .systemMedium) { PickupWidget() } timeline: { PickupEntry.sample }
