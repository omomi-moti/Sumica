import Foundation
import RealityKit
import Testing
@testable import Sumica

struct CleaningPaceTests {
    let bar = Song.secondsPerBar

    @Test(arguments: AreaKind.allCases) func 決めた時間ですっかり綺麗になる(kind: AreaKind) {
        let total = CleaningPace.strokesToClean(kind, bar: bar), duration = Tuning.cleaningDuration(for: kind)
        #expect(CleaningPace.strokeCount(at: duration - 1, bar: bar) == total - 1)
        #expect(CleaningPace.strokeCount(at: duration, bar: bar) == total)
    }

    @Test func 綺麗になったあとも道具は動き続ける() {
        let counts = stride(from: 0.0, through: 1_200, by: 11).map { CleaningPace.strokeCount(at: $0, bar: bar) }
        #expect(counts.first == 0)
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func 途中でやめたら進んだ分だけ残る() {
        #expect(CleaningPace.kept(afterStrokes: 0, of: 13) == 0)
        #expect(CleaningPace.kept(afterStrokes: 3, of: 12) == 0.5)
        #expect(CleaningPace.kept(afterStrokes: 40, of: 13) == 1)
    }

    /// 家具の陰や隅まで、埃も散らかった物も残さない
    @Test(arguments: AreaKind.allCases) func 時間が来たら拭き残しがない(kind: AreaKind) throws {
        let stage = RoomStage(layout: .initial)
        stage.tracked = Set(AreaKind.allCases)
        stage.dirtiness = { _ in 0.6 }
        stage.showLive()
        for _ in 0..<20 { stage.tick(1 / 20) }
        let state = try #require(stage.states[kind]), area = try #require(stage.model.zones[kind])
        #expect(state.grains.contains { $0.entity.isEnabled })
        stage.beginSession(kind)
        for step in 1...13 {
            stage.advanceSession(stroke: step, of: 13)
            // 途中の一筆は、次の一筆が残りを引き継ぐ。最後だけ終わりまで動かす
            for _ in 0..<(step < 13 ? 2 : 140) { stage.tick(1 / 20) }
        }
        #expect(state.grains.allSatisfy { !$0.entity.isEnabled })
        #expect(area.clutter.allSatisfy { !$0.entity.isEnabled })
        #expect((state.layer?.coverage ?? 1) > 0.999)
        // 往復して磨く間も、綺麗なまま
        for step in 14...40 {
            stage.advanceSession(stroke: step, of: 13)
            stage.tick(1 / 20)
        }
        #expect(state.grains.allSatisfy { !$0.entity.isEnabled })
    }
}
