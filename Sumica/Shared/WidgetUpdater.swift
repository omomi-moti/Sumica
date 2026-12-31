import Foundation
import WidgetKit

/// 記録が変わるたびに、ウィジェットへ渡す写しを作り直す
final class WidgetUpdater {
    /// 部屋の写真を撮ってよいか。撮る間は画面が一瞬止まるので、動きのある場面を避ける
    var isCalm: () -> Bool = { false }

    private let room: RoomStore
    private let garage: GarageStore
    private let settings: SettingsStore
    private let clock: AppClock
    private let folder: WidgetFolder?
    /// アプリの部屋と同じ部品。写真のために作り直すと、その間画面が止まる
    private let kit: Kit
    private var waiting: Task<Void, Never>?
    /// 最後に撮った部屋
    private var taken: (areas: [AreaSnapshot], layout: RoomLayout, aways: [OffPeriod], cat: CatKind, day: Int)?

    init(room: RoomStore, garage: GarageStore, settings: SettingsStore, clock: AppClock, kit: Kit, folder: WidgetFolder? = .shared) {
        self.room = room
        self.garage = garage
        self.settings = settings
        self.clock = clock
        self.kit = kit
        self.folder = folder
    }

    /// 時間を進めている間の記録は、本当のことではないので渡さない。今に戻ると、もう一度呼ばれる
    func update() {
        guard let folder, !clock.isTraveling else { return }
        let snapshot = WidgetSnapshot(
            areas: room.recordedAreas, bins: garage.bins, deadline: garage.record.deadline, closures: garage.record.closures, aways: settings.aways
        )
        if snapshot != folder.snapshot {
            try? folder.write(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        }
        takePhotosWhenCalm(folder)
    }

    private func takePhotosWhenCalm(_ folder: WidgetFolder) {
        waiting?.cancel()
        waiting = Task {
            repeat {
                try? await Task.sleep(for: .seconds(1.5))
                if Task.isCancelled { return }
            } while !isCalm() || clock.isTraveling
            await takePhotos(folder)
        }
    }

    private func takePhotos(_ folder: WidgetFolder) async {
        let areas = room.recordedAreas, layout = room.layout, aways = settings.aways, cat = settings.cat, now = clock.realNow
        guard !areas.isEmpty else {
            taken = nil
            return folder.removeAlbum()
        }
        let day = now.dayKey
        if let taken, taken == (areas, layout, aways, cat, day) { return }
        guard let studio = RoomStudio(layout: layout, kit: kit, catKind: cat, tracked: Set(areas.map(\.kind)), pixels: 540) else { return }
        let snapshot = WidgetSnapshot(areas: areas, bins: [], deadline: ClockTime(hour: 0), closures: [], aways: aways)
        for days in RoomAlbum.days {
            let levels = Dictionary(uniqueKeysWithValues: snapshot.dirtiness(at: now.addingTimeInterval(Double(days) * 86_400)).map { ($0.kind, $0.value) })
            for isNight in [false, true] {
                guard let photo = await studio.photo(hour: isNight ? 20.5 : 10, dirtiness: { levels[$0] ?? 0 }), !Task.isCancelled else { return }
                try? folder.write(photo: photo, RoomAlbum.file(daysLater: days, isNight: isNight))
            }
        }
        try? folder.write(RoomAlbum(takenAt: now))
        taken = (areas, layout, aways, cat, day)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.room.rawValue)
    }
}
