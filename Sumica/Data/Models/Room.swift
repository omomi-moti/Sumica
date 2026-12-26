import Foundation
import SwiftData

// 永続化するのは部屋の状態だけ。汚れ度は保存せず、毎回時刻から計算する

@Model
final class Room {
    var id: UUID
    var createdAt: Date
    @Relationship(deleteRule: .cascade) var areas: [Area]
    /// 間取り（`RoomLayout` の JSON）。検索も並べ替えもしないので、まとめて1つの値にする
    var layoutData: Data?
    /// 曜日・約束・日ごとの返事
    var planData: Data?

    init(createdAt: Date) {
        id = UUID()
        self.createdAt = createdAt
        areas = []
    }
}
