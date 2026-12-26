import Foundation
import Testing
@testable import Sumica

struct OffPeriodTests {
    let trip = [OffPeriod(from: at(0), until: at(3))]

    @Test func 終わりの時刻ちょうどからは休みではない() {
        #expect(trip.contains(at(0)))
        #expect(trip.contains(at(2, 23.9)))
        #expect(!trip.contains(at(3)))
        #expect(!trip.contains(at(-1, 23.9)))
    }

    @Test(arguments: [
        // 休む前から休み明けまで／休みの途中まで／休む前だけ／休みの途中から
        (-2, 5, 3.0), (-2, 1, 1), (-2, -1, 0), (1, 5, 2),
    ] as [(Int, Int, Double)])
    func 休んだ分だけ後ろへずれる(_ date: Int, _ now: Int, _ days: Double) {
        #expect(trip.shifted(at(date), asOf: at(now)) == at(date).addingTimeInterval(days * day))
    }

    @Test func 二度休んでいてもずらした時刻から元に戻せる() {
        let trips = [OffPeriod(from: at(-20), until: at(-15)), OffPeriod(from: at(-4), until: at(-2))]
        for days in 0..<30 {
            let wanted = at(-days, 6)
            #expect(trips.shifted(trips.unshifted(wanted, asOf: noon), asOf: noon) == wanted)
        }
        #expect(trips.unshifted(noon, asOf: noon) == noon)
    }
}
