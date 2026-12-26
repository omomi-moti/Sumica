import Foundation
import Testing
@testable import Sumica

struct UpkeepTests {
    private func area(_ kind: AreaKind = .desk, daysAgo: Double, halfLife: Double = 2) -> AreaSnapshot {
        AreaSnapshot(id: UUID(), kind: kind, lastVerifiedCleanAt: noon.addingTimeInterval(-daysAgo * day), halfLife: halfLife * day)
    }

    // MARK: - 汚れ度

    @Test(arguments: [(0, 0), (2, 0.5), (4, 0.75), (6, 0.875)]) func 半減期ごとに残りの清潔さが半分になる(daysAgo: Double, expected: Double) {
        #expect(abs(Upkeep.dirtiness(of: area(daysAgo: daysAgo), now: noon) - expected) < 0.0001)
    }

    @Test func 未来に掃除した記録でも汚れ度は0を下回らない() {
        #expect(Upkeep.dirtiness(of: area(daysAgo: -3), now: noon) == 0)
    }

    /// 30日空いた区画でも、掃除した割合だけ見た目が綺麗になる
    @Test(arguments: [1, 5, 30], [0, 0.25, 0.7, 1]) func 途中までの掃除は汚れ度の割合で効く(daysAgo: Double, ratio: Double) {
        let area = area(daysAgo: daysAgo), before = Upkeep.dirtiness(of: area, now: noon)
        let cleaned = Upkeep.partiallyCleaned(lastVerifiedCleanAt: area.lastVerifiedCleanAt, now: noon, ratio: ratio, halfLife: area.halfLife)
        #expect(abs(Upkeep.dirtiness(lastVerifiedCleanAt: cleaned, now: noon, halfLife: area.halfLife) - before * (1 - ratio)) < 0.001)
    }

    // MARK: - 問いと通知

    @Test func いちばん汚れた区画は経過した日数ではなく汚れ度で選ぶ() {
        let slow = area(.bed, daysAgo: 5, halfLife: 6), fast = area(.desk, daysAgo: 3, halfLife: 1.5)
        #expect(Upkeep.dirtiest([slow, fast], at: noon)?.kind == .desk)
        #expect(Upkeep.dirtiest([], at: noon) == nil)
    }

    @Test func 同じ汚れ方なら先に並んでいる区画を選ぶ() {
        #expect(Upkeep.dirtiest([area(.bath, daysAgo: 3), area(.toilet, daysAgo: 3)], at: noon)?.kind == .bath)
    }

    @Test func 最初の7日間は綺麗でも聞きそのあとは汚れてから聞く() {
        let clean = area(daysAgo: 0), dirty = area(daysAgo: 2)
        #expect(Upkeep.shouldAsk(clean, createdAt: at(-6), at: noon))
        #expect(!Upkeep.shouldAsk(clean, createdAt: at(-8), at: noon))
        #expect(Upkeep.shouldAsk(dirty, createdAt: at(-8), at: noon))
    }
}
