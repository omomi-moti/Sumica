import Foundation
@testable import Sumica

/// 2026-12-23（水）12:00。テストの「今」は必ずここから数える。
/// 端末のタイムゾーンで作るので、CI（UTC）でも手元（JST）でも同じ結果になる
let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12))!
let day: TimeInterval = 86_400
let hour: TimeInterval = 3_600
/// `noon` の日の 0:00 から数えた日時。`at(1, 8)` は翌日（木）の 8:00
func at(_ days: Int, _ hours: Double = 0) -> Date { noon.addingTimeInterval(Double(days) * day + (hours - 12) * hour) }
