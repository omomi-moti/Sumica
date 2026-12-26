import Foundation

/// 掃除のあいだだけ流れる曲。音源ファイルは持たず、波形を計算して作る。
/// 種を「区画＋日付」にするので、同じ区画でも日ごとに違う曲になる。
/// 5つの重なりに分けておき、時間とともに1つずつ足す
nonisolated struct Song: Sendable {
    static let rate = 44_100.0
    static let secondsPerBeat = 60.0 / 96.0
    static let secondsPerBar = secondsPerBeat * 4
    /// 前半と後半で進行と旋律を変え、40秒で1周する
    static let beats = 64

    var layers: [[Float]]

    /// 区画ごとの調。主音の MIDI 番号
    static func key(for seed: String) -> Int {
        var random = SeededRandom("key-" + seed)
        return 60 + [0, 2, -3, 5, -5, -1][Int(random.next() % 6)]
    }

    static func compose(seed: String, key root: Int) -> Song {
        var random = SeededRandom("song-" + seed)
        // 主音からの半音数。どれも明るく終わらない、回り続ける進行
        let progressions: [[[Int]]] = [
            [[0, 4, 7, 11], [9, 12, 16, 19], [5, 9, 12, 16], [7, 11, 14, 17]],
            [[5, 9, 12, 16], [7, 11, 14, 17], [4, 7, 11, 14], [9, 12, 16, 19]],
            [[0, 4, 7, 11], [4, 7, 11, 14], [5, 9, 12, 16], [7, 12, 14, 17]],
            [[2, 5, 9, 12], [7, 11, 14, 17], [0, 4, 7, 11], [9, 12, 16, 19]],
        ]
        let arpeggios = [[0, 2, 1, 3, 2, 1, 3, 2], [0, 1, 2, 3, 2, 3, 1, 2], [3, 1, 2, 0, 1, 2, 3, 1]]
        // 五音音階を行き来する旋律。4小節目は休み、呼吸を作る
        let scale = [0, 2, 4, 7, 9, 12, 14, 16, 19]
        let rhythms: [[Double]] = [[0, 1.5, 2, 3], [0, 0.5, 1.5, 2.5], [0.5, 1, 2, 3.5], [0, 2, 2.5, 3]]

        let empty = [Float](repeating: 0, count: Int(rate * secondsPerBeat * Double(beats)))
        var pad = empty, brush = empty, bass = empty, pluck = empty, bell = empty
        let first = Int(random.next() % 4)
        var place = 4
        for half in 0..<2 {
            let chords = progressions[(first + half) % 4]
            let arpeggio = arpeggios[Int(random.next() % 3)]
            let motif = rhythms[Int(random.next() % 4)], answer = rhythms[Int(random.next() % 4)]
            for bar in 0..<8 {
                let chord = chords[bar % 4], start = Double((half * 8 + bar) * 4)
                for tone in chord { Tone.add(.pad, root + tone, at: start * secondsPerBeat, seconds: secondsPerBeat * 4.4, gain: 0.050, to: &pad) }
                // 根音は低いところへ畳む
                let low = root - 24 + (chord[0] > 6 ? chord[0] - 12 : chord[0])
                for (beat, gain) in [(0.0, Float(0.24)), (1.5, 0.14), (2.0, 0.20), (3.5, 0.12)] {
                    Tone.add(.bass, beat == 3.5 ? low + 7 : low, at: (start + beat) * secondsPerBeat, seconds: 0.7, gain: gain, to: &bass)
                }
                for (step, index) in arpeggio.enumerated() {
                    Tone.add(.pluck, root + 12 + chord[index], at: (start + Double(step) * 0.5) * secondsPerBeat, seconds: 0.9, gain: step.isMultiple(of: 4) ? 0.10 : 0.07, to: &pluck)
                }
                for beat in 0..<4 {
                    let at = start + Double(beat)
                    if beat.isMultiple(of: 2) { Tone.kick(at: at * secondsPerBeat, gain: 0.24, to: &brush) }
                    Tone.sweep(at: (at + 0.5) * secondsPerBeat, gain: 0.035, to: &brush, &random)
                    if !beat.isMultiple(of: 2) { Tone.sweep(at: at * secondsPerBeat, gain: 0.085, to: &brush, &random) }
                }
                guard bar % 4 != 3 else { continue }
                for beat in bar.isMultiple(of: 2) ? motif : answer {
                    place = min(max(place + Int(random.next() % 5) - 2, 0), scale.count - 1)
                    Tone.add(.bell, root + 12 + scale[place], at: (start + beat) * secondsPerBeat, seconds: 1.6, gain: 0.08, to: &bell)
                }
            }
        }
        return Song(layers: [pad, brush, bass, pluck, bell])
    }
}

/// 綺麗になった瞬間の音
nonisolated struct CleaningSounds: Sendable {
    /// 1つ綺麗になるたびに、音階を1段ずつ上がる
    var pops: [[Float]]
    /// 「終わった」を押してから弾けるまでの、吸い込む音
    var gather: [Float]
    var burst: [Float]
    /// 指でこすったときの「シュッ」
    var wipes: [[Float]]

    static func compose(key root: Int, gatherSeconds: Double) -> CleaningSounds {
        var random = SeededRandom("sounds")
        let scale = [0, 2, 4, 7, 9]
        func degree(_ i: Int) -> Int { scale[i % 5] + 12 * (i / 5) }

        let pops = (0..<14).map { step in
            var buffer = [Float](repeating: 0, count: Int(Song.rate * 0.8))
            Tone.add(.mallet, root + 12 + degree(step), at: 0, seconds: 0.7, gain: 0.34, to: &buffer)
            Tone.add(.bell, root + 24 + degree(step), at: 0.015, seconds: 0.5, gain: 0.07, to: &buffer)
            return buffer
        }

        var gather = [Float](repeating: 0, count: Int(Song.rate * gatherSeconds))
        Tone.rise(gain: 0.22, to: &gather, &random)
        // だんだん詰まっていく駆け上がり
        var at = 0.0, gap = 0.17, step = 0
        while at < gatherSeconds - 0.08 {
            Tone.add(.pluck, root + degree(step), at: at, seconds: min(0.3, gatherSeconds - at), gain: 0.10 + 0.012 * Float(step), to: &gather)
            at += gap
            gap = max(0.045, gap * 0.84)
            step += 1
        }

        var burst = [Float](repeating: 0, count: Int(Song.rate * 4.2))
        Tone.kick(at: 0, gain: 0.55, to: &burst)
        for tone in [0, 4, 7, 11, 14] { Tone.add(.pad, root + tone, at: 0, seconds: 3.6, gain: 0.05, to: &burst) }
        for tone in [0, 7, 12, 16] { Tone.add(.mallet, root + tone, at: 0, seconds: 1.4, gain: 0.16, to: &burst) }
        Tone.add(.bass, root - 24, at: 0, seconds: 2.4, gain: 0.30, to: &burst)
        Tone.splash(gain: 0.20, to: &burst, &random)
        for i in 0..<11 { Tone.add(.bell, root + 12 + degree(i), at: 0.05 + Double(i) * 0.055, seconds: 2.2, gain: 0.075, to: &burst) }

        let wipes = (0..<3).map { _ in
            var buffer = [Float](repeating: 0, count: Int(Song.rate * 0.2))
            Tone.sweep(at: 0, gain: 0.16, to: &buffer, &random)
            return buffer
        }
        // 曲に重ねても割れないよう、いちばん大きい山をそろえる
        return CleaningSounds(
            pops: pops.map { leveled($0, to: 0.26) }, gather: leveled(gather, to: 0.45), burst: leveled(burst, to: 0.68), wipes: wipes
        )
    }

    private static func leveled(_ samples: [Float], to peak: Float) -> [Float] {
        let loudest = samples.reduce(0) { max($0, abs($1)) }
        return loudest > 0 ? samples.map { $0 * peak / loudest } : samples
    }
}

/// 音の素。どれも `buffer` へ足し込む。末尾からはみ出した余韻は先頭へ回し、繰り返しの継ぎ目を消す
nonisolated enum Tone {
    enum Voice { case pad, bass, pluck, bell, mallet }

    static func add(_ voice: Voice, _ midi: Int, at start: Double, seconds: Double, gain: Float, to buffer: inout [Float]) {
        let step = Float(2 * Double.pi * 440 * pow(2, Double(midi - 69) / 12) / Song.rate)
        let offset = Int(start * Song.rate), total = Float(seconds)
        for i in 0..<Int(seconds * Song.rate) {
            let t = Float(i) / Float(Song.rate), p = step * Float(i)
            // 短い立ち上がりと立ち下がりで、ぷつっという雑音を防ぐ
            let edge = min(1, t / 0.004) * min(1, (total - t) / 0.03)
            let value: Float = switch voice {
            case .pad: (sin(p) + 0.5 * sin(p * 1.004) + 0.16 * sin(p * 2)) * min(1, t / 0.35) * min(1, (total - t) / 0.5)
            case .bass: (sin(p) + 0.22 * sin(p * 2)) * exp(-t * 2.6) * edge
            case .pluck: (sin(p) * exp(-t * 5) + 0.22 * sin(p * 4) * exp(-t * 13)) * edge
            case .bell: (sin(p) * exp(-t * 2.6) + 0.26 * sin(p * 2.76) * exp(-t * 6)) * edge
            // 木琴。4倍音がすぐ消えて「ポン」と丸く聞こえる
            case .mallet: (sin(p) * exp(-t * 7) + 0.35 * sin(p * 4) * exp(-t * 26) + 0.12 * sin(p * 10) * exp(-t * 60)) * edge
            }
            buffer[(offset + i) % buffer.count] += value * gain
        }
    }

    static func kick(at start: Double, gain: Float, to buffer: inout [Float]) {
        let offset = Int(start * Song.rate)
        var phase: Float = 0
        for i in 0..<Int(0.28 * Song.rate) {
            let t = Float(i) / Float(Song.rate)
            phase += 2 * .pi * (46 + 60 * exp(-t * 32)) / Float(Song.rate)
            buffer[(offset + i) % buffer.count] += sin(phase) * exp(-t * 13) * min(1, t / 0.003) * gain
        }
    }

    /// ほうきで掃くような「シャッ」
    static func sweep(at start: Double, gain: Float, to buffer: inout [Float], _ random: inout SeededRandom) {
        let offset = Int(start * Song.rate)
        var low: Float = 0
        for i in 0..<Int(0.19 * Song.rate) {
            let t = Float(i) / Float(Song.rate)
            let noise = random.unit() * 2 - 1
            low += (noise - low) * 0.35
            let swell = min(1, t / 0.05) * exp(-max(0, t - 0.05) * 26)
            buffer[(offset + i) % buffer.count] += (noise - low) * swell * gain
        }
    }

    /// 終わりへ向かって明るく、大きくなる風の音
    static func rise(gain: Float, to buffer: inout [Float], _ random: inout SeededRandom) {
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

    /// 弾けた瞬間に広がるしぶき
    static func splash(gain: Float, to buffer: inout [Float], _ random: inout SeededRandom) {
        var low: Float = 0
        for i in 0..<Int(1.6 * Song.rate) {
            let t = Float(i) / Float(Song.rate)
            let noise = random.unit() * 2 - 1
            low += (noise - low) * 0.45
            buffer[i] += (noise - low) * exp(-t * 4.2) * min(1, t / 0.004) * gain
        }
    }
}
