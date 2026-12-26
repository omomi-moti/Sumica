import Foundation
import Testing
@testable import Sumica

struct TrashTargetTests {
    @Test func ごみの通知は種類と収集日を持って戻る() throws {
        let notice = NoticePlan.Notice(date: at(0, 20), pickup: at(1), message: .eve([.burnable, .paper], rare: nil))
        let target = try #require(TrashTarget(notice))
        #expect(TrashTarget(userInfo: target.userInfo) == target)
        #expect(TrashTarget(userInfo: [:]) == nil)
        #expect(TrashTarget(NoticePlan.Notice(date: at(0, 8), message: .question(.desk))) == nil)
    }
}
