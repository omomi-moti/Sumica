import Foundation

/// 日付を持たない、1日のうちの時刻
struct ClockTime: Codable, Equatable {
    var hour: Int
    var minute = 0

    init(hour: Int, minute: Int = 0) {
        self.hour = hour
        self.minute = minute
    }

    init(_ date: Date, calendar: Calendar) {
        self.init(hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
    }

    func date(on day: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
}
