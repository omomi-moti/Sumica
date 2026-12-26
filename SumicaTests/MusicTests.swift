import Foundation
import Testing
@testable import Sumica

/// 掃除中の曲の選び方と、曲に合わせた掃除の進み方
struct MusicTests {
    @Test(arguments: [(0, MusicMood.night), (4.99, .night), (5, .morning), (9.99, .morning), (10, .day), (15.99, .day), (16, .evening), (18.99, .evening), (19, .night), (23.99, .night)])
    func 時刻に合う曲を選ぶ(hour: Double, mood: MusicMood) {
        #expect(MusicMood.at(hour: hour) == mood)
    }

    @Test func 曲を選ぶまでは時間に合わせ選んだら覚えておく() {
        let defaults = emptyDefaults(), settings = SettingsStore(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }
        #expect(settings.music == nil)
        settings.music = .evening
        #expect(SettingsStore(defaults: defaults).music == .evening)
        settings.music = nil
        #expect(SettingsStore(defaults: defaults).music == nil)
        // 曲を変えても、通知は組み直さない
        #expect(changes == 0)
    }

    @Test(arguments: MusicMood.allCases)
    func モップも楽器も小節の頭で動く(mood: MusicMood) {
        let bar = mood.secondsPerBar
        // 小節の途中では何も変わらない
        for index in 0..<120 {
            let start = Double(index) * bar + 0.001, end = Double(index + 1) * bar - 0.001
            #expect(CleaningPace.strokeCount(at: start, bar: bar) == CleaningPace.strokeCount(at: end, bar: bar))
            #expect(CleaningPace.layerGains(at: start, bar: bar) == CleaningPace.layerGains(at: end, bar: bar))
        }
        #expect(CleaningPace.strokeCount(at: 0, bar: bar) == 0)
        #expect(CleaningPace.strokeCount(at: 245, bar: bar) == CleaningPace.strokes.count)
        #expect(CleaningPace.layerGains(at: 0, bar: bar) == [1, 1, 0, 0, 0])
        #expect(CleaningPace.layerGains(at: 40, bar: bar) == [1, 1, 1, 1, 1])
    }

    @Test(arguments: MusicMood.allCases)
    func 和音は手の届く範囲で決めた音だけを押さえる(mood: MusicMood) {
        let book = mood.songbook
        var hand = [55, 60, 64, 67]
        for chord in (book.verses + book.bridges).flatMap(\.self) {
            hand = chord.voicing(key: 62, near: hand, in: 52...74)
            #expect(hand.count == 4 && hand == hand.sorted())
            #expect(hand[3] - hand[0] <= 16)
            #expect(hand.allSatisfy { (52...74).contains($0) && chord.pitches.contains(($0 - 62 + 12) % 12) })
        }
    }

    /// 録音を読めないと無音になるので、どの重なりも鳴っていることまで見る
    @Test(arguments: MusicMood.allCases)
    func どの曲も5つの重なりが鳴る(mood: MusicMood) {
        let song = Song.compose(mood, seed: "desk-20813", key: 60)
        #expect(song.layers.count == 5)
        for layer in song.layers {
            let bars = Double(layer.count) / Instrument.rate / mood.secondsPerBar
            #expect(abs(bars - bars.rounded()) < 0.0001)
            #expect(layer.contains { abs($0) > 0.05 })
        }
        // 同じ場所でも、日が違えば別の曲になる
        #expect(Song.compose(mood, seed: "desk-20814", key: 60).layers != song.layers)
    }
}
