import SwiftUI
import WidgetKit

/// 今の部屋の写真と、いちばん気になる場所
struct RoomWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.room.rawValue, provider: RoomProvider()) { RoomGlance(entry: $0) }
            .configurationDisplayName(Copy.roomWidget)
            .description(Copy.roomWidgetNote)
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct RoomEntry: TimelineEntry {
    let date: Date
    /// まだ部屋がなければ nil
    var words: (place: String, state: String)?
    var photo: URL?
    var isNight = false
}

struct RoomProvider: TimelineProvider {
    /// 写真を1枚ずつ持つので、ごみの日より短くする
    private static let days = 3

    func placeholder(in context: Context) -> RoomEntry { RoomEntry(date: .now, words: Copy.roomGlance(worst: nil, average: 0, isAway: false)) }
    func getSnapshot(in context: Context, completion: @escaping (RoomEntry) -> Void) { completion(entry(at: .now, .shared)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RoomEntry>) -> Void) {
        let folder = WidgetFolder.shared, now = Date.now, calendar = Calendar.current, today = calendar.startOfDay(for: now)
        // 朝と夕方に、写真の光と汚れを今に合わせる
        let turns = (0..<Self.days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .flatMap { day in [6, 18].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) } }
            .filter { $0 > now }
        completion(Timeline(entries: ([now] + turns).map { entry(at: $0, folder) }, policy: .atEnd))
    }

    private func entry(at date: Date, _ folder: WidgetFolder?) -> RoomEntry {
        guard let folder, let snapshot = folder.snapshot, !snapshot.areas.isEmpty else { return RoomEntry(date: date) }
        let levels = snapshot.dirtiness(at: date)
        return RoomEntry(
            date: date,
            words: Copy.roomGlance(
                worst: levels.first.flatMap { $0.value >= Tuning.notificationThreshold ? $0.kind : nil },
                average: levels.reduce(0) { $0 + min($1.value, Tuning.dirtinessDisplayCap) } / Double(levels.count), isAway: snapshot.isAway(at: date)
            ),
            photo: folder.album.map { folder.photo($0.file(at: date, calendar: .current)) },
            isNight: RoomAlbum.isNight(date, calendar: .current)
        )
    }
}

private struct RoomGlance: View {
    let entry: RoomEntry

    private var sky: Sky { Sky.at(hour: entry.isNight ? 20.5 : 10) }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let photo = entry.photo.flatMap({ UIImage(contentsOfFile: $0.path()) }) {
                // 色を抜く表示でも、部屋だけは見えるようにする
                Image(uiImage: photo).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill().accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let words = entry.words {
                    Text(words.place).font(.ui(13)).fontWeight(.bold).lineLimit(1)
                    Text(words.state).font(.ui(11)).lineLimit(1)
                } else {
                    Text(Copy.widgetEmpty).font(.ui(14))
                }
            }
            .minimumScaleFactor(0.8)
            .foregroundStyle(entry.isNight ? Palette.pureWhite.color : Palette.ink.color)
            .padding(.horizontal, 14).padding(.bottom, 10)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .widgetURL(WidgetKind.room.url)
        .containerBackground(for: .widget) { LinearGradient(colors: [sky.top.color, sky.bottom.color], startPoint: .top, endPoint: .bottom) }
    }
}
