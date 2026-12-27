import Foundation
//計算に渡す区画の状態
struct AreaSnapshot: Identifiable, Codable, Equatable {
    let id: UUID
    let kind: AreaKind
    let lastVerifiedCleanAt: Date
    let halfLife: TimeInterval
}
