import Foundation

/// 綺麗になった瞬間の音。曲と同じ楽器で鳴らし、調もそろえる
nonisolated struct CleaningSounds: Sendable {
    /// 1つ綺麗になるたびに、音階を1段ずつ上がる
    var pops: [[Float]]
    /// 「終わった」を押してから弾けるまでの、駆け上がり
    var gather: [Float]
    var burst: [Float]
    /// 指でこすったときの「シュッ」
    var wipes: [[Float]]

    static func compose(key root: Int, gatherSeconds: Double) -> CleaningSounds {
        let band = Band()
        var random = SeededRandom("sounds")
        let scale = [0, 2, 4, 7, 9]
        func degree(_ i: Int) -> Int { scale[i % 5] + 12 * (i / 5) }
        func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(Instrument.rate * seconds)) }

        let pops = (0..<14).map { step in
            var buffer = silence(1.4)
            band.play(.marimba, root + degree(step), at: 0, length: 0.9, velocity: 0.75, into: &buffer)
            band.play(.glockenspiel, root + 24 + degree(step), at: 0.012, length: 0.9, velocity: 0.45, gain: 0.7, into: &buffer)
            return buffer
        }

        var gather = silence(gatherSeconds)
        // だんだん詰まっていく駆け上がり
        var at = 0.0, gap = 0.17, step = 0
        while at < gatherSeconds - 0.08 {
            band.play(.marimba, root + degree(step), at: at, length: min(0.25, gatherSeconds - at - 0.06), velocity: 0.45 + 0.04 * Float(step), into: &gather)
            at += gap
            gap = max(0.045, gap * 0.84)
            step += 1
        }
        rise(gain: 0.05, to: &gather, &random)

        var burst = silence(4.6)
        band.hit(.kick, at: 0, velocity: 0.9, into: &burst)
        band.hit(.clap, at: 0.004, velocity: 0.4, into: &burst)
        band.play(.bass, 33 + (root - 33) % 12, at: 0, length: 2, velocity: 0.9, into: &burst)
        for (order, tone) in [0, 4, 7, 11, 14].enumerated() { band.play(.piano, root + tone, at: Double(order) * 0.012, length: 2.6, velocity: 0.7, into: &burst) }
        for (order, tone) in [12, 16, 19].enumerated() { band.play(.vibraphone, root + tone, at: 0.01 + Double(order) * 0.02, length: 3, velocity: 0.7, into: &burst) }
        for i in 0..<9 { band.play(.glockenspiel, root + 24 + degree(i), at: 0.05 + Double(i) * 0.06, length: 1.6, velocity: 0.55, into: &burst) }
        band.play(.chimes, slot: 0, at: 0.12, gain: 0.35, into: &burst)

        let wipes = (0..<4).map { slot in
            var buffer = silence(1.2)
            band.play(.stir, slot: slot, at: 0, gain: 1, into: &buffer)
            // 録音のいちばん鳴っている所だけを、短く切り出す
            return faded(Array(buffer[Int(Instrument.rate * 0.18)..<Int(Instrument.rate * 0.42)]))
        }
        // 曲に重ねても割れないよう、いちばん大きい山をそろえる
        return CleaningSounds(
            pops: pops.map { leveled($0, to: 0.26) }, gather: leveled(gather, to: 0.40), burst: leveled(burst, to: 0.68), wipes: wipes.map { leveled($0, to: 0.16) }
        )
    }

    private static func leveled(_ samples: [Float], to peak: Float) -> [Float] {
        let loudest = samples.reduce(0) { max($0, abs($1)) }
        return loudest > 0 ? samples.map { $0 * peak / loudest } : samples
    }

    private static func faded(_ samples: [Float]) -> [Float] {
        samples.indices.map { samples[$0] * sin(.pi * Float($0) / Float(samples.count)) }
    }

    /// 終わりへ向かって明るく、大きくなる風の音
    private static func rise(gain: Float, to buffer: inout [Float], _ random: inout SeededRandom) {
        var low: Float = 0, lower: Float = 0
        for i in buffer.indices {
            let t = Float(i) / Float(buffer.count)
            let noise = random.unit() * 2 - 1
            low += (noise - low) * (0.03 + 0.5 * t * t)
            lower += (low - lower) * 0.02
            // 弾ける直前に一瞬だけ息を止める
            buffer[i] += (low - lower) * t * t * gain * min(1, (1 - t) / 0.06) * 2.4
        }
    }
}
