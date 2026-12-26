import Foundation
import Testing
@testable import Sumica

/// 文字の色は、どの地の上でも 4.5:1 以上になる
struct ContrastTests {
    @Test func 見出しは一日中どの汚れ具合でも読める() {
        for minute in stride(from: 0, through: 1440, by: 5) {
            for grey: Float in [0, 0.5, 1] {
                let sky = Sky.at(hour: Double(minute) / 60).dulled(grey), ground = sky.top.mixed(sky.bottom, 0.12)
                #expect(ground.contrast(with: ground.label) >= 4.5, "\(minute / 60)時\(minute % 60)分 汚れ\(grey)")
            }
        }
    }

    @Test(arguments: AreaKind.allCases) func 区画の色の上の名前が読める(kind: AreaKind) {
        let tile = Palette.tile(for: kind)
        #expect(tile.contrast(with: tile.label) >= 4.5)
    }

    @Test func コントラスト比の計算が合っている() {
        #expect(abs(Palette.pureWhite.contrast(with: Palette.pureBlack) - 21) < 0.01)
        #expect(abs(Palette.pureWhite.contrast(with: Palette.pureWhite) - 1) < 0.01)
    }
}
