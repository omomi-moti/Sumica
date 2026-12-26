import Accelerate

/// 掃除のあいだだけ流れる曲。録った楽器の音を、その場で譜面どおりに重ねて作る。
/// 種を「区画＋日付」にするので、同じ雰囲気でも日ごとに和音・旋律・伴奏の組み合わせが変わる。
/// 5つの重なり（和音・リズム・低音・彩り・旋律）に分けておき、時間とともに1つずつ足す
nonisolated struct Song: Sendable {
    let mood: MusicMood
    var layers: [[Float]]

    /// 区画ごとの調。主音の MIDI 番号
    static func key(for seed: String) -> Int {
        var random = SeededRandom("key-" + seed)
        return 60 + [0, 2, -3, 5, -5, -1][Int(random.next() % 6)]
    }

    static func compose(_ mood: MusicMood, seed: String, key: Int) -> Song {
        var player = Player(mood: mood, seed: seed, key: key)
        player.perform()
        return Song(mood: mood, layers: player.layers)
    }
}

/// 譜面を選んで弾く。人が弾いたように、強さと間合いを少しずつ揺らす
nonisolated private struct Player {
    private enum Layer: Int, CaseIterable { case harmony, rhythm, bass, color, melody }

    private let mood: MusicMood, book: Songbook, key: Int
    /// 8小節ずつの組み立て。中間で和音も旋律も変え、歌い出しへ戻る
    private let chords: [Chord]
    private let theme: Theme
    private let pattern: Int
    private let band = Band()
    private var random: SeededRandom
    var layers: [[Float]]

    init(mood: MusicMood, seed: String, key: Int) {
        self.mood = mood
        self.key = key
        book = mood.songbook
        random = SeededRandom("song-\(mood.rawValue)-" + seed)
        let verse = book.verses[Int(random.next() % UInt64(book.verses.count))]
        let bridge = book.bridges[Int(random.next() % UInt64(book.bridges.count))]
        theme = book.themes[Int(random.next() % UInt64(book.themes.count))]
        pattern = Int(random.next() % 2)
        // ゆっくりな夜は16小節、ほかは24小節。どれも40〜60秒で1周する
        chords = verse + verse + bridge + bridge + (mood == .night ? [] : verse + verse)
        let empty = [Float](repeating: 0, count: Int((Double(chords.count) * mood.secondsPerBar * Instrument.rate).rounded()))
        layers = Layer.allCases.map { _ in empty }
    }

    mutating func perform() {
        switch mood {
        case .morning: morning()
        case .day: day()
        case .evening: evening()
        case .night: night()
        }
        sing()
        for (index, level) in levels.enumerated() { layers[index] = vDSP.multiply(level, layers[index]) }
    }

    /// 楽器ごとの録音の大きさの差をならし、旋律が前に、伴奏が後ろに聞こえるようにする
    private var levels: [Float] {
        switch mood {
        case .morning: [0.85, 1, 1.2, 1.5, 1.6]
        case .day: [0.85, 0.75, 0.9, 0.8, 1.6]
        case .evening: [0.6, 0.95, 0.95, 1.1, 1.6]
        case .night: [1.4, 1.5, 1.4, 1.3, 1.5]
        }
    }

    // MARK: - 弾き方

    /// 裏拍を後ろへずらして、はずませる
    private var swing: Double {
        switch mood {
        case .day: 0.62
        case .night: 0.64
        case .morning, .evening: 0.5
        }
    }

    /// 小節と拍を秒に直す。`late` はわざと遅らせる分（秒）
    private mutating func time(_ bar: Int, _ beat: Double, late: Double = 0) -> Double {
        let whole = beat.rounded(.down), part = beat - whole
        let swung = part < 0.5 ? part * 2 * swing : swing + (part - 0.5) * 2 * (1 - swing)
        return (Double(bar * 4) + whole + swung) * mood.secondsPerBeat + late + Double(random.range(-1...1) + random.range(-1...1)) * 0.004
    }

    /// 4小節ごとにゆるくふくらみ、中間でいちばん大きくなる
    private func swell(_ bar: Int) -> Float { [0.92, 0.96, 1, 0.97][bar % 4] * (isBridge(bar) ? 1.05 : 0.97) }
    private func isBridge(_ bar: Int) -> Bool { (8..<16).contains(bar) }
    private func isFill(_ bar: Int) -> Bool { bar % 8 == 7 }

    private mutating func play(
        _ instrument: Instrument, _ midi: Int, _ layer: Layer, bar: Int, beat: Double, length: Double, velocity: Float, late: Double = 0
    ) {
        let strength = min(1, velocity * swell(bar) * random.range(0.92...1.08))
        band.play(instrument, midi, at: time(bar, beat, late: late), length: length * mood.secondsPerBeat, velocity: strength, into: &layers[layer.rawValue])
    }

    /// 和音を鳴らす。1音ずつわずかにずらし、いちばん上を少しだけ強くする
    private mutating func strum(
        _ instrument: Instrument, _ notes: [Int], _ layer: Layer, bar: Int, beat: Double, length: Double, velocity: Float, spread: Double, isUp: Bool = false
    ) {
        for (order, note) in (isUp ? notes.reversed() : notes).enumerated() {
            play(instrument, note, layer, bar: bar, beat: beat, length: length, velocity: velocity * (note == notes.last ? 1.08 : 0.94), late: Double(order) * spread)
        }
    }

    private mutating func hit(_ hit: Hit, bar: Int, beat: Double, velocity: Float, late: Double = 0) {
        band.hit(hit, at: time(bar, beat, late: late), velocity: velocity * swell(bar) * random.range(0.86...1.1), into: &layers[Layer.rhythm.rawValue])
    }

    /// 根音を、その楽器の低い音域に置く
    private func low(_ chord: Chord, from floor: Int, plus interval: Int = 0) -> Int {
        floor + ((key + chord.root + interval - floor) % 12 + 12) % 12
    }

    private func chord(after bar: Int) -> Chord { chords[(bar + 1) % chords.count] }

    /// 5度。減和音のように5度が下がる和音では、その音にする
    private func fifth(of chord: Chord) -> Int { chord.tones.contains(6) ? 6 : 7 }

    /// 次の根音へ半音か全音で近づく音
    private mutating func approach(_ bar: Int) -> Int {
        let next = low(chord(after: bar), from: 33)
        return next + (random.next() % 2 == 0 ? -1 : (next > 38 ? -2 : 2))
    }

    // MARK: - 朝: ギターのつまびき、手拍子、ピアノ、鉄琴

    private mutating func morning() {
        var hand = [52, 57, 60, 64], keys = [64, 67, 72, 76]
        let picks = pattern == 0 ? [(0.5, 1), (1, 2), (1.5, 3), (2.5, 1), (3, 3), (3.5, 2)] : [(0.5, 2), (1, 3), (1.5, 1), (2, 2), (2.5, 3), (3.5, 2)]
        for (bar, chord) in chords.enumerated() {
            hand = chord.voicing(key: key, near: hand, in: 50...70)
            play(.guitar, low(chord, from: 40), .harmony, bar: bar, beat: 0, length: 2.2, velocity: 0.74)
            play(.guitar, low(chord, from: 40, plus: fifth(of: chord)), .harmony, bar: bar, beat: 2, length: 1.9, velocity: 0.62)
            for (beat, string) in picks { play(.guitar, hand[string], .harmony, bar: bar, beat: beat, length: 1.6, velocity: beat == 1 || beat == 3 ? 0.6 : 0.5) }
            if isFill(bar) { strum(.guitar, hand, .harmony, bar: bar, beat: 3, length: 1, velocity: 0.55, spread: 0.018) }

            hit(.softKick, bar: bar, beat: 0, velocity: 0.55)
            hit(.softKick, bar: bar, beat: 2.5, velocity: 0.35)
            for step in 0..<8 {
                let beat = Double(step) / 2, isBack = step % 4 == 2
                hit(step.isMultiple(of: 2) ? .shake : .shakeBack, bar: bar, beat: beat, velocity: isBack ? 0.95 : step.isMultiple(of: 2) ? 0.66 : 0.45)
            }
            if isBridge(bar) || bar >= 16 { for beat in [1.0, 3] { hit(.clap, bar: bar, beat: beat, velocity: 0.34) } }

            play(.bass, low(chord, from: 33), .bass, bar: bar, beat: 0, length: 1.8, velocity: 0.8)
            play(.bass, low(chord, from: 33, plus: fifth(of: chord)), .bass, bar: bar, beat: 2, length: 1.3, velocity: 0.62)
            if bar % 2 == 1 { play(.bass, approach(bar), .bass, bar: bar, beat: 3.5, length: 0.45, velocity: 0.55) }

            keys = chord.voicing(key: key, near: keys, in: 62...81)
            strum(.piano, keys, .color, bar: bar, beat: 0, length: 2.4, velocity: 0.42, spread: 0.012)
            strum(.piano, Array(keys.suffix(2)), .color, bar: bar, beat: 2.5, length: 1.4, velocity: 0.34, spread: 0.01)
        }
    }

    // MARK: - 昼: はずむピアノ、ドラム、歩くベース、ギターの刻み、マリンバ

    private mutating func day() {
        var hand = [55, 60, 64, 67], strings = [59, 62, 67, 71]
        let stabs = pattern == 0 ? [(0.0, 0.4), (1.5, 0.35), (2.5, 0.9)] : [(0.5, 0.35), (1.5, 0.35), (3.0, 0.4)]
        for (bar, chord) in chords.enumerated() {
            hand = chord.voicing(key: key, near: hand, in: 53...74)
            for (beat, length) in stabs { strum(.piano, hand, .harmony, bar: bar, beat: beat, length: length, velocity: beat == 1.5 ? 0.7 : 0.6, spread: 0.004) }
            play(.piano, low(chord, from: 45), .harmony, bar: bar, beat: 0, length: 0.8, velocity: 0.58)
            play(.piano, low(chord, from: 45, plus: fifth(of: chord)), .harmony, bar: bar, beat: 2, length: 0.8, velocity: 0.52)

            hit(.kick, bar: bar, beat: 0, velocity: 0.6)
            hit(.kick, bar: bar, beat: 2, velocity: 0.48)
            if bar % 2 == 1 { hit(.softKick, bar: bar, beat: 2.5, velocity: 0.6) }
            for beat in [1.0, 3] { hit(.snare, bar: bar, beat: beat, velocity: 0.5, late: 0.004) }
            if isBridge(bar) || bar >= 16 { for beat in [1.0, 3] { hit(.clap, bar: bar, beat: beat, velocity: 0.3) } }
            for step in 0..<8 { hit(step.isMultiple(of: 2) ? .hat : .softHat, bar: bar, beat: Double(step) / 2, velocity: step.isMultiple(of: 2) ? 0.9 : 0.7) }
            if isFill(bar) { for (beat, velocity) in [(2.5, Float(0.4)), (3.5, 0.55)] { hit(.snare, bar: bar, beat: beat, velocity: velocity) } } else { hit(.ghost, bar: bar, beat: 3.5, velocity: 0.3) }

            // 歩くように、和音の音をたどって次の根音へ向かう
            let root = low(chord, from: 33), third = chord.tones.contains(3) ? 3 : 4
            let walk = pattern == 0 ? [root, root + third, root + fifth(of: chord)] : [root, root + fifth(of: chord), root + 9 - (third == 3 ? 2 : 0)]
            for (beat, note) in (walk + [approach(bar)]).enumerated() {
                play(.bass, note, .bass, bar: bar, beat: Double(beat), length: 0.85, velocity: beat.isMultiple(of: 2) ? 0.78 : 0.68)
            }

            strings = chord.voicing(key: key, near: strings, in: 57...76)
            for beat in [1.0, 3] { strum(.guitar, strings, .color, bar: bar, beat: beat, length: 0.22, velocity: 0.55, spread: 0.007) }
            strum(.guitar, Array(strings.suffix(3)), .color, bar: bar, beat: 3.5, length: 0.2, velocity: 0.4, spread: 0.006, isUp: true)
        }
    }

    // MARK: - 夕方: ボサノバのギター、縁打ちと振り物、ベース、ビブラフォン、ピアノ

    private mutating func evening() {
        var hand = [52, 57, 60, 64], bars = [67, 71, 74, 79]
        // 2小節でひと回りする刻み
        let comps: [[[(Double, Double)]]] = [
            [[(0, 1.2), (1.5, 1.2), (3, 1.2)], [(1, 1.2), (2.5, 1.3)]],
            [[(0, 0.8), (1, 1.2), (2.5, 1.2)], [(0.5, 1.2), (2, 0.8), (3, 0.9)]],
        ]
        let rims: [[Double]] = [[0, 1.5, 3], [1, 2.5]]
        for (bar, chord) in chords.enumerated() {
            hand = chord.voicing(key: key, near: hand, in: 52...70)
            for (beat, length) in comps[pattern][bar % 2] { strum(.guitar, hand, .harmony, bar: bar, beat: beat, length: length, velocity: beat == 0 ? 0.56 : 0.62, spread: 0.006) }
            play(.guitar, low(chord, from: 40), .harmony, bar: bar, beat: 0, length: 1.8, velocity: 0.66)
            play(.guitar, low(chord, from: 40, plus: fifth(of: chord)), .harmony, bar: bar, beat: 2, length: 1.7, velocity: 0.56)

            for (beat, velocity) in [(0.0, Float(0.5)), (1.5, 0.28), (2, 0.44), (3.5, 0.28)] { hit(.softKick, bar: bar, beat: beat, velocity: velocity) }
            for beat in rims[bar % 2] { hit(.rim, bar: bar, beat: beat, velocity: 0.5) }
            for step in 0..<8 { hit(step.isMultiple(of: 2) ? .shake : .shakeBack, bar: bar, beat: Double(step) / 2, velocity: [0.7, 0.42, 0.52, 0.56][step % 4]) }

            let root = low(chord, from: 33), five = low(chord, from: 33, plus: fifth(of: chord))
            play(.bass, root, .bass, bar: bar, beat: 0, length: 1.35, velocity: 0.8)
            play(.bass, five, .bass, bar: bar, beat: 1.5, length: 0.4, velocity: 0.56)
            play(.bass, five, .bass, bar: bar, beat: 2, length: 1.35, velocity: 0.72)
            play(.bass, low(self.chord(after: bar), from: 33), .bass, bar: bar, beat: 3.5, length: 0.4, velocity: 0.54)

            bars = chord.voicing(key: key, near: bars, in: 62...84)
            strum(.vibraphone, Array(bars.suffix(3)), .color, bar: bar, beat: bar.isMultiple(of: 2) ? 0.5 : 0, length: 2.6, velocity: 0.42, spread: 0.02)
        }
    }

    // MARK: - 夜: やわらかいピアノ、ブラシ、ベース、ギター、ビブラフォン

    private mutating func night() {
        var hand = [55, 59, 62, 65], strings = [64, 67, 71, 74]
        for (bar, chord) in chords.enumerated() {
            hand = chord.voicing(key: key, near: hand, in: 53...71)
            strum(.piano, hand, .harmony, bar: bar, beat: 0, length: 2.3, velocity: 0.54, spread: 0.014)
            strum(.piano, hand, .harmony, bar: bar, beat: pattern == 0 ? 2.5 : 3, length: 1.1, velocity: 0.42, spread: 0.01)

            hit(.softKick, bar: bar, beat: 0, velocity: 0.55)
            for beat in [1.0, 3] {
                hit(.brush, bar: bar, beat: beat, velocity: 0.42, late: 0.012)
                hit(.foot, bar: bar, beat: beat, velocity: 0.22)
            }
            for beat in [1.5, 3.5] { hit(.softBrush, bar: bar, beat: beat, velocity: 0.4) }
            // スネアの皮をなでる音。2拍で1回まわす
            for (order, beat) in [0.0, 2].enumerated() {
                band.play(.stir, slot: (bar * 2 + order) % 4, at: time(bar, beat), gain: 0.22 * swell(bar), into: &layers[Layer.rhythm.rawValue])
            }

            play(.bass, low(chord, from: 33), .bass, bar: bar, beat: 0, length: 2.3, velocity: 0.76)
            if bar % 2 == 1 { play(.bass, low(chord, from: 33, plus: fifth(of: chord)), .bass, bar: bar, beat: 2.5, length: 0.9, velocity: 0.56) }
            play(.bass, approach(bar), .bass, bar: bar, beat: 3.5, length: 0.45, velocity: 0.52)

            // 旋律の息つぎに、ギターがそっと答える
            strings = chord.voicing(key: key, near: strings, in: 60...79)
            let reply = pattern == 0 ? [(2.0, 1), (2.5, 2), (3, 3)] : [(1.5, 3), (2, 2), (3, 1)]
            for (beat, string) in reply { play(.guitar, strings[string], .color, bar: bar, beat: beat, length: 1.8, velocity: bar.isMultiple(of: 2) ? 0.4 : 0.52) }
        }
    }

    // MARK: - 旋律

    private mutating func sing() {
        let section = [theme.a, theme.answer, theme.a, theme.close]
        let phrases = section + [theme.b, theme.bAnswer, theme.b, theme.close] + (chords.count > 16 ? section : [])
        for (index, phrase) in phrases.enumerated() {
            // 戻ってきた歌い出しは、同じ節に飾りを足して弾く
            let isReturn = index >= 8 || index % 4 == 2
            for note in phrase {
                let bar = index * 2 + Int(note.beat / 4), beat = note.beat.truncatingRemainder(dividingBy: 4)
                let midi = pitch(note.degree, over: chords[bar], isLong: note.length >= 1 || beat == 0 || beat == 2)
                let accent: Float = beat == 0 || beat == 2 ? 0.68 : 0.6
                if isReturn, note.length >= 1.5, random.next() % 2 == 0 {
                    // 半拍のさらに半分だけ早く、上から滑り込む
                    play(lead, pitch(note.degree + 1, over: chords[bar], isLong: false), .melody, bar: bar, beat: beat, length: 0.2, velocity: 0.42, late: -0.11)
                }
                play(lead, midi, .melody, bar: bar, beat: beat, length: note.length + ring, velocity: accent)
                if index >= 8 { double(midi, bar: bar, beat: beat, length: note.length) }
                if mood == .night, note.length >= 2 { play(lead, below(midi, in: chords[bar]), .melody, bar: bar, beat: beat, length: note.length, velocity: 0.42, late: 0.015) }
            }
        }
    }

    private var lead: Instrument {
        switch mood {
        case .morning: .glockenspiel
        case .day: .marimba
        case .evening: .piano
        case .night: .vibraphone
        }
    }

    /// 打って鳴らす楽器は、次の音に少し重なるまで響かせる
    private var ring: Double { mood == .evening ? 0.1 : 0.8 }

    /// 最後の8小節は、別の楽器が旋律に重なる
    private mutating func double(_ midi: Int, bar: Int, beat: Double, length: Double) {
        switch mood {
        case .morning: play(.guitar, midi - 12 > 79 ? midi - 24 : midi - 12, .melody, bar: bar, beat: beat, length: length, velocity: 0.5)
        case .day: play(.glockenspiel, midi + 12, .melody, bar: bar, beat: beat, length: length + 0.5, velocity: 0.46)
        case .evening: play(.vibraphone, midi, .melody, bar: bar, beat: beat, length: length, velocity: 0.5)
        case .night: break
        }
    }

    /// 音階の何番目かを、高さに直す。長い音や拍の頭は、そのときの和音に含まれる音へ寄せる
    private func pitch(_ degree: Int, over chord: Chord, isLong: Bool) -> Int {
        let scale = [0, 2, 4, 5, 7, 9, 11]
        let plain = scale[(degree % 7 + 7) % 7] + 12 * (degree >= 0 ? degree / 7 : (degree - 6) / 7)
        let inside = chord.pitches
        func isIn(_ note: Int) -> Bool { inside.contains((note % 12 + 12) % 12) }
        // 短い音でも、和音の音と半音でぶつかるなら寄せる
        let clashes = !isIn(plain) && (isIn(plain - 1) || isIn(plain + 1))
        var note = plain
        if isLong || clashes, !isIn(plain) { note = [-1, 1, -2, 2, -3, 3].map { plain + $0 }.first(where: isIn) ?? plain }
        return key + book.melodyOffset + note
    }

    /// 旋律のすぐ下の、和音の音
    private func below(_ midi: Int, in chord: Chord) -> Int {
        (3...9).map { midi - $0 }.first { chord.pitches.contains((($0 - key) % 12 + 12) % 12) } ?? midi - 5
    }
}
