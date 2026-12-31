import Foundation
import RealityKit
import Testing
@testable import Sumica

struct CleaningPaceTests {
    @Test(arguments: AreaKind.allCases, MusicMood.allCases) func 決めた時間ですっかり綺麗になる(kind: AreaKind, mood: MusicMood) {
        let bar = mood.secondsPerBar, total = CleaningPace.strokesToClean(kind, bar: bar), duration = Tuning.cleaningDuration(for: kind)
        // 曲の小節にそろえるので、数秒は前後する
        #expect(CleaningPace.strokeCount(at: duration - 6, bar: bar) < total)
        #expect(CleaningPace.strokeCount(at: duration + 6, bar: bar) >= total)
    }

    @Test(arguments: MusicMood.allCases) func 綺麗になったあとも道具は動き続ける(mood: MusicMood) {
        let counts = stride(from: 0.0, through: 1_200, by: 11).map { CleaningPace.strokeCount(at: $0, bar: mood.secondsPerBar) }
        #expect(counts.first == 0)
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func 途中でやめたら進んだ分だけ残る() {
        #expect(CleaningPace.kept(afterStrokes: 0, of: 13) == 0)
        #expect(CleaningPace.kept(afterStrokes: 3, of: 12) == 0.5)
        #expect(CleaningPace.kept(afterStrokes: 40, of: 13) == 1)
    }

    /// 家具の陰や隅まで、埃も散らかった物も残さない
    @Test func 時間が来たら拭き残しがない() throws {
        let stage = RoomStage(layout: .initial)
        stage.dirtiness = { _ in 0.6 }
        stage.showLive()
        for _ in 0..<20 { stage.tick(1 / 20) }
        for kind in AreaKind.allCases {
            let state = try #require(stage.states[kind]), area = try #require(stage.model.zones[kind])
            #expect(state.grains.contains { stage.grains[$0.index].scale > 0 })
            stage.beginSession(kind)
            for step in 1...13 {
                stage.advanceSession(stroke: step, of: 13)
                // 途中の一筆は、次の一筆が残りを引き継ぐ。最後だけ、埃が玉に届くまで動かす
                for _ in 0..<(step < 13 ? 1 : 120) { stage.tick(1 / 20) }
            }
            #expect(state.grains.allSatisfy { stage.grains[$0.index].scale == 0 }, "\(kind)")
            #expect(area.clutter.allSatisfy { !$0.entity.isEnabled }, "\(kind)")
            #expect((state.layer?.coverage ?? 1) > 0.999, "\(kind)")
            // 往復して磨く間も、綺麗なまま
            for step in 14...26 {
                stage.advanceSession(stroke: step, of: 13)
                stage.tick(1 / 20)
            }
            #expect(state.grains.allSatisfy { stage.grains[$0.index].scale == 0 }, "\(kind)")
            stage.endSession()
        }
    }
}
