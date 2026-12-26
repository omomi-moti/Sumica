import Accelerate
import AVFAudio

/// 本物の楽器を1音ずつ録ったもの。出どころは docs/music.md。
/// 1つのファイルに、同じ長さの枠で音を並べてある
nonisolated enum Instrument: String, CaseIterable {
    case guitar, piano, vibraphone, marimba, glockenspiel, bass, drums, stir, chimes

    static let rate = 44_100.0

    /// 1音ぶんの枠の長さ（秒）
    var slot: Double {
        switch self {
        case .guitar: 2.4
        case .piano: 2.8
        case .vibraphone: 3.4
        case .marimba: 1.3
        case .glockenspiel: 1.9
        case .bass: 2.0
        case .drums: 0.6
        case .stir: 0.95
        case .chimes: 3.6
        }
    }

    /// 録ってある高さ。並び順はファイルと同じ
    var notes: [Int] {
        switch self {
        case .guitar: [40, 43, 45, 47, 50, 52, 54, 56, 58, 60, 62, 64, 66, 67, 69, 71, 74, 76, 79]
        case .piano: Array(stride(from: 45, through: 77, by: 2)) + [81, 85]
        case .vibraphone: [60, 64, 67, 71, 74, 77, 81, 84, 88]
        case .marimba: [48, 55, 59, 65, 72, 79, 83, 89]
        case .glockenspiel: [79, 84, 91, 96, 103]
        case .bass: [31, 34, 38, 41, 45, 48, 52]
        case .drums, .stir, .chimes: []
        }
    }

    /// 弱く弾いた音のあとに、強く弾いた音が並ぶ
    var hasLoudTakes: Bool { self == .piano || self == .marimba || self == .glockenspiel }

    /// 音を止めてから消えるまで（秒）。鳴らしたままにする楽器は長い
    var release: Double {
        switch self {
        case .guitar: 0.14
        case .piano: 0.18
        case .bass: 0.07
        case .vibraphone: 0.6
        default: 0.4
        }
    }
}

/// 打楽器の1打。同じ音が続くと機械に聞こえるので、どれも数回ぶん録ってある
nonisolated enum Hit {
    case softKick, kick, ghost, snare, rim, softHat, hat, foot, softBrush, brush, shake, shakeBack, clap

    /// `drums` の枠の番号
    var takes: Range<Int> {
        switch self {
        case .softKick: 0..<2
        case .kick: 2..<4
        case .ghost: 4..<7
        case .snare: 7..<11
        case .rim: 11..<14
        case .softHat: 14..<18
        case .hat: 18..<22
        case .foot: 22..<25
        case .softBrush: 25..<29
        case .brush: 29..<33
        case .shake: 33..<37
        case .shakeBack: 37..<41
        case .clap: 41..<45
        }
    }
}

/// 録音を読んで、決められた時刻に重ねる。使う音だけを読み、曲ができたら捨てる
nonisolated final class Band {
    private struct Key: Hashable {
        let instrument: Instrument, slot: Int, semitones: Int
    }

    private var files: [Instrument: AVAudioFile] = [:]
    private var takes: [Key: [Float]] = [:]
    private var lastSlot: [Instrument: Int] = [:]
    private var turn = 0

    /// 高さのある楽器を1音鳴らす。`length` で止め、`velocity`（0〜1）で強さと音色を変える
    func play(_ instrument: Instrument, _ midi: Int, at start: Double, length: Double, velocity: Float, gain: Float = 1, into buffer: inout [Float]) {
        let near = instrument.notes.indices.sorted { abs(instrument.notes[$0] - midi) < abs(instrument.notes[$1] - midi) }
        guard var pick = near.first else { return }
        // 同じ音の繰り返しは、隣の高さで録った音と弾き分ける
        if lastSlot[instrument] == pick, near.count > 1, abs(instrument.notes[near[1]] - midi) <= 3 { pick = near[1] }
        lastSlot[instrument] = pick
        var slot = pick
        if instrument == .bass { slot += (turn % 2) * instrument.notes.count }
        if instrument.hasLoudTakes, velocity > 0.6 { slot += instrument.notes.count }
        turn += 1
        mix(take(instrument, slot, midi - instrument.notes[pick]), at: start, length: length, release: instrument.release, gain: gain * pow(velocity, 1.4), into: &buffer)
    }

    func hit(_ hit: Hit, at start: Double, velocity: Float, into buffer: inout [Float]) {
        let takes = hit.takes
        turn += 1
        mix(take(.drums, takes.lowerBound + turn % takes.count, 0), at: start, length: 1, release: 0.1, gain: velocity, into: &buffer)
    }

    /// 高さのない音を、枠を指定して鳴らす
    func play(_ instrument: Instrument, slot: Int, at start: Double, gain: Float, into buffer: inout [Float]) {
        mix(take(instrument, slot, 0), at: start, length: instrument.slot, release: 0.1, gain: gain, into: &buffer)
    }

    // MARK: - 音を読む

    private func take(_ instrument: Instrument, _ slot: Int, _ semitones: Int) -> [Float] {
        let key = Key(instrument: instrument, slot: slot, semitones: semitones)
        if let made = takes[key] { return made }
        let made = shifted(read(instrument, slot), by: semitones)
        takes[key] = made
        return made
    }

    private func read(_ instrument: Instrument, _ slot: Int) -> [Float] {
        if files[instrument] == nil {
            files[instrument] = Bundle.main.url(forResource: instrument.rawValue, withExtension: "m4a").flatMap { try? AVAudioFile(forReading: $0) }
        }
        let count = Int(instrument.slot * Instrument.rate)
        guard let file = files[instrument],
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count)) else { return [] }
        file.framePosition = AVAudioFramePosition(slot * count)
        guard (try? file.read(into: buffer, frameCount: AVAudioFrameCount(count))) != nil, let data = buffer.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: data, count: Int(buffer.frameLength)))
    }

    /// 読む速さを変えて高さをずらす。録音どうしの間を埋めるだけなので、数半音まで
    private func shifted(_ source: [Float], by semitones: Int) -> [Float] {
        guard semitones != 0, source.count > 8 else { return source }
        let ratio = pow(2, Double(semitones) / 12)
        let count = Int(Double(source.count - 4) / ratio)
        return [Float](unsafeUninitializedCapacity: count) { result, filled in
            source.withUnsafeBufferPointer { s in
                for i in 0..<count {
                    let at = Double(i) * ratio, k = Int(at), t = Float(at - Double(k))
                    let a = s[max(0, k - 1)], b = s[k], c = s[k + 1], d = s[k + 2]
                    result[i] = b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
                }
            }
            filled = count
        }
    }

    // MARK: - 重ねる

    /// 末尾からはみ出した余韻は先頭へ回し、繰り返しの継ぎ目を消す
    private func mix(_ take: [Float], at start: Double, length: Double, release: Double, gain: Float, into buffer: inout [Float]) {
        let size = buffer.count, held = min(take.count, Int(length * Instrument.rate))
        let total = min(take.count, held + Int(release * Instrument.rate))
        guard total > 0, size > 0 else { return }
        let origin = (Int(start * Instrument.rate) % size + size) % size
        take.withUnsafeBufferPointer { source in
            buffer.withUnsafeMutableBufferPointer { target in
                var from = 0
                while from < total {
                    let to = (origin + from) % size
                    let isHeld = from < held
                    let count = min((isHeld ? held : total) - from, size - to)
                    // 止めたあとは、まっすぐ小さくして消す
                    var level = isHeld ? gain : gain * Float(total - from) / Float(total - held)
                    var step = isHeld ? 0 : -gain / Float(total - held)
                    vDSP_vrampmuladd(source.baseAddress! + from, 1, &level, &step, target.baseAddress! + to, 1, vDSP_Length(count))
                    from += count
                }
            }
        }
    }
}
