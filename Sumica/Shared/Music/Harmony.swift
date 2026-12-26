/// 和音。`root` は曲の主音から、`tones` は根音からの半音数。根音はベースが弾くので、響きを決める音だけを持つ
nonisolated struct Chord {
    let root: Int
    let tones: [Int]

    static func add9(_ root: Int) -> Chord { Chord(root: root, tones: [0, 4, 7, 14]) }
    static func six(_ root: Int) -> Chord { Chord(root: root, tones: [0, 4, 7, 9]) }
    static func major(_ root: Int) -> Chord { Chord(root: root, tones: [4, 7, 11, 14]) }
    static func minor(_ root: Int) -> Chord { Chord(root: root, tones: [3, 7, 10, 14]) }
    static func minor7(_ root: Int) -> Chord { Chord(root: root, tones: [0, 3, 7, 10]) }
    static func minor6(_ root: Int) -> Chord { Chord(root: root, tones: [3, 7, 9, 14]) }
    static func seven(_ root: Int) -> Chord { Chord(root: root, tones: [0, 4, 7, 10]) }
    static func thirteen(_ root: Int) -> Chord { Chord(root: root, tones: [4, 10, 14, 21]) }
    /// 次の和音へ強く引っぱる、少し濁った7の和音
    static func altered(_ root: Int) -> Chord { Chord(root: root, tones: [4, 10, 13, 20]) }
    static func suspended(_ root: Int) -> Chord { Chord(root: root, tones: [5, 10, 14, 21]) }
    static func diminished(_ root: Int) -> Chord { Chord(root: root, tones: [0, 3, 6, 9]) }

    /// 主音から数えた、この和音に含まれる音（0〜11）
    var pitches: Set<Int> { Set((tones + [0]).map { (root + $0) % 12 }) }

    /// 前の和音の指から、いちばん動きが少ない押さえ方。`range` の中に収める
    func voicing(key: Int, near previous: [Int], in range: ClosedRange<Int>) -> [Int] {
        let choices = tones.map { tone in range.filter { ($0 - key - root - tone) % 12 == 0 } }
        var best: (notes: [Int], cost: Int)?
        func search(_ index: Int, _ notes: [Int]) {
            guard index < choices.count else {
                let sorted = notes.sorted()
                // 低いところで音が近すぎると濁り、広がりすぎると1人では弾けない
                guard sorted[sorted.count - 1] - sorted[0] <= 16,
                      zip(sorted, sorted.dropFirst()).allSatisfy({ $1 - $0 >= ($0 < 52 ? 4 : 1) }) else { return }
                var cost = 0
                for (a, b) in zip(sorted, previous) { cost += abs(a - b) }
                if cost < best?.cost ?? .max { best = (sorted, cost) }
                return
            }
            for note in choices[index] { search(index + 1, notes + [note]) }
        }
        search(0, [])
        return best?.notes ?? previous
    }
}

/// 旋律のひと節。2小節（8拍）ぶんの、拍・長さ・音階の何番目か（0 がド、7 が上のド）
typealias Phrase = [(beat: Double, length: Double, degree: Int)]

/// 旋律の主題。`a` は歌い出し、`answer` はその返し、`close` は締め。`b` は中間の聞かせどころ
nonisolated struct Theme {
    let a: Phrase, answer: Phrase, close: Phrase, b: Phrase, bAnswer: Phrase
}

/// 曲の材料。ここから日ごとに選んで組み合わせる
nonisolated struct Songbook {
    /// 4小節ずつの和音の流れ
    let verses: [[Chord]], bridges: [[Chord]]
    let themes: [Theme]
    /// 旋律の「ド」を、主音から何半音上に置くか
    let melodyOffset: Int
}

extension MusicMood {
    nonisolated var songbook: Songbook {
        switch self {
        case .morning: Self.morningBook
        case .day: Self.dayBook
        case .evening: Self.eveningBook
        case .night: Self.nightBook
        }
    }

    private nonisolated static let morningBook = Songbook(
        verses: [
            [.add9(0), .minor7(4), .major(5), .six(7)],
            [.add9(0), .six(7), .minor7(9), .major(5)],
            [.major(5), .add9(0), .minor7(2), .six(7)],
        ],
        bridges: [
            [.minor7(9), .minor7(4), .major(5), .six(7)],
            [.major(5), .six(7), .minor7(4), .minor7(9)],
        ],
        themes: [
            Theme(
                a: [(0, 1, 4), (1, 0.5, 2), (1.5, 1, 4), (2.5, 1.5, 7), (4.5, 0.5, 6), (5, 1, 4), (6, 2, 2)],
                answer: [(0, 1, 5), (1, 0.5, 4), (1.5, 1, 5), (2.5, 1.5, 7), (4.5, 0.5, 5), (5, 1, 4), (6, 2, 1)],
                close: [(0, 0.5, 5), (0.5, 0.5, 4), (1, 1, 2), (2, 1, 1), (3, 0.5, 2), (3.5, 3, 0)],
                b: [(0, 1.5, 7), (1.5, 0.5, 6), (2, 1, 4), (3, 2, 5), (5.5, 0.5, 4), (6, 0.5, 5), (6.5, 1.5, 6)],
                bAnswer: [(0, 1.5, 5), (1.5, 0.5, 4), (2, 1, 2), (3, 3, 4)]
            ),
            Theme(
                a: [(0, 0.5, 2), (0.5, 0.5, 4), (1, 1.5, 4), (2.5, 0.5, 2), (3, 0.5, 1), (3.5, 1, 0), (5, 0.5, 2), (5.5, 0.5, 4), (6, 2, 5)],
                answer: [(0, 0.5, 2), (0.5, 0.5, 4), (1, 1.5, 4), (2.5, 0.5, 5), (3, 0.5, 4), (3.5, 1, 2), (5, 0.5, 1), (5.5, 0.5, 2), (6, 2, 1)],
                close: [(0, 0.5, 4), (0.5, 0.5, 2), (1, 1.5, 1), (2.5, 0.5, 2), (3, 0.5, 1), (3.5, 3, 0)],
                b: [(0.5, 0.5, 4), (1, 0.5, 5), (1.5, 1.5, 7), (3, 1, 6), (4.5, 0.5, 4), (5, 0.5, 5), (5.5, 2, 4)],
                bAnswer: [(0.5, 0.5, 2), (1, 0.5, 4), (1.5, 1.5, 5), (3, 1, 4), (4.5, 0.5, 2), (5, 0.5, 1), (5.5, 2, 1)]
            ),
        ],
        melodyOffset: 24
    )

    private nonisolated static let dayBook = Songbook(
        verses: [
            [.six(0), .minor7(9), .minor7(2), .seven(7)],
            [.six(0), .seven(4), .major(5), .minor6(5)],
            [.major(5), .seven(7), .minor7(4), .minor7(9)],
        ],
        bridges: [
            [.major(5), .minor7(4), .minor7(2), .seven(7)],
            [.minor7(9), .seven(2), .minor7(2), .seven(7)],
        ],
        themes: [
            Theme(
                a: [(0, 0.5, 4), (0.5, 0.5, 5), (1, 0.5, 7), (1.5, 1, 4), (2.5, 0.5, 5), (3, 0.5, 4), (3.5, 1, 2), (5, 0.5, 2), (5.5, 0.5, 4), (6, 0.5, 5), (6.5, 1, 4)],
                answer: [(0, 0.5, 4), (0.5, 0.5, 5), (1, 0.5, 7), (1.5, 1, 4), (2.5, 0.5, 5), (3, 0.5, 4), (3.5, 1, 2), (5, 0.5, 1), (5.5, 0.5, 2), (6, 0.5, 4), (6.5, 1, 1)],
                close: [(0, 0.5, 4), (0.5, 0.5, 5), (1, 0.5, 7), (1.5, 0.5, 9), (2, 0.5, 8), (2.5, 1, 7), (4, 0.5, 4), (4.5, 0.5, 5), (5, 0.5, 6), (5.5, 1.5, 7)],
                b: [(0, 1, 9), (1, 0.5, 7), (1.5, 1, 8), (2.5, 0.5, 7), (3, 1, 5), (4, 1, 8), (5, 0.5, 6), (5.5, 1, 7), (6.5, 1, 4)],
                bAnswer: [(0, 1, 7), (1, 0.5, 5), (1.5, 1, 7), (2.5, 0.5, 5), (3, 1, 4), (4.5, 0.5, 4), (5, 0.5, 5), (5.5, 0.5, 6), (6, 1.5, 8)]
            ),
            Theme(
                a: [(0, 0.5, 0), (0.5, 0.5, 2), (1, 1, 4), (2, 0.5, 4), (2.5, 0.5, 5), (3, 1, 4), (4.5, 0.5, 2), (5, 0.5, 0), (5.5, 1, 2)],
                answer: [(0, 0.5, 0), (0.5, 0.5, 2), (1, 1, 4), (2, 0.5, 5), (2.5, 0.5, 4), (3, 1, 7), (4.5, 0.5, 5), (5, 0.5, 4), (5.5, 1, 1)],
                close: [(0, 0.5, 7), (0.5, 0.5, 5), (1, 1, 4), (2, 0.5, 2), (2.5, 0.5, 4), (3, 0.5, 2), (3.5, 0.5, 1), (4, 2, 0)],
                b: [(0.5, 0.5, 5), (1, 0.5, 5), (1.5, 0.5, 7), (2, 1.5, 9), (4.5, 0.5, 4), (5, 0.5, 4), (5.5, 0.5, 6), (6, 1.5, 7)],
                bAnswer: [(0.5, 0.5, 5), (1, 0.5, 5), (1.5, 0.5, 4), (2, 1.5, 5), (4, 0.5, 4), (4.5, 0.5, 5), (5, 0.5, 6), (5.5, 1.5, 8)]
            ),
        ],
        melodyOffset: 12
    )

    private nonisolated static let eveningBook = Songbook(
        verses: [
            [.major(0), .thirteen(2), .minor(2), .thirteen(7)],
            [.major(0), .diminished(1), .minor(2), .thirteen(7)],
            [.minor(2), .thirteen(7), .major(0), .altered(9)],
        ],
        bridges: [
            [.major(5), .minor6(5), .minor7(4), .altered(9)],
            [.minor6(5), .thirteen(10), .major(0), .altered(9)],
        ],
        themes: [
            Theme(
                a: [(0.5, 0.5, 4), (1, 0.5, 4), (1.5, 1, 5), (2.5, 1, 4), (3.5, 2.5, 2), (6.5, 0.5, 1), (7, 1, 2)],
                answer: [(0.5, 0.5, 4), (1, 0.5, 4), (1.5, 1, 5), (2.5, 1, 6), (3.5, 3, 4)],
                close: [(0.5, 0.5, 2), (1, 0.5, 4), (1.5, 1, 2), (2.5, 1, 1), (3.5, 3.5, 0)],
                b: [(0, 1.5, 7), (1.5, 1, 6), (2.5, 1, 5), (3.5, 2, 6), (6, 0.5, 4), (6.5, 1, 5)],
                bAnswer: [(0, 1.5, 5), (1.5, 1, 4), (2.5, 1, 2), (3.5, 3.5, 4)]
            ),
            Theme(
                a: [(0, 2.5, 6), (2.5, 0.5, 4), (3, 0.5, 5), (3.5, 2, 4), (6, 0.5, 2), (6.5, 1, 4)],
                answer: [(0, 2.5, 5), (2.5, 0.5, 4), (3, 0.5, 2), (3.5, 3.5, 1)],
                close: [(0, 1.5, 5), (1.5, 0.5, 4), (2, 1, 2), (3, 0.5, 1), (3.5, 3.5, 0)],
                b: [(0.5, 1, 7), (1.5, 0.5, 8), (2, 1.5, 7), (3.5, 1.5, 5), (5.5, 0.5, 4), (6, 0.5, 5), (6.5, 1, 7)],
                bAnswer: [(0.5, 1, 6), (1.5, 0.5, 5), (2, 1.5, 4), (3.5, 3, 2)]
            ),
        ],
        melodyOffset: 12
    )

    private nonisolated static let nightBook = Songbook(
        verses: [
            [.minor(2), .thirteen(7), .major(0), .minor(9)],
            [.major(5), .minor7(4), .minor(2), .major(0)],
            [.major(0), .minor(9), .major(5), .suspended(7)],
        ],
        bridges: [
            [.major(5), .minor6(5), .minor7(4), .altered(9)],
            [.minor(9), .thirteen(2), .minor(2), .suspended(7)],
        ],
        themes: [
            Theme(
                a: [(0, 1, 4), (1, 0.5, 2), (1.5, 2, 1), (4.5, 0.5, 2), (5, 2.5, 4)],
                answer: [(0, 1, 5), (1, 0.5, 4), (1.5, 2, 2), (4.5, 0.5, 1), (5, 2.5, 2)],
                close: [(0, 1.5, 4), (1.5, 0.5, 2), (2, 1.5, 1), (4, 3, 0)],
                b: [(0.5, 0.5, 5), (1, 1.5, 7), (2.5, 1, 6), (4, 1, 5), (5, 0.5, 4), (5.5, 2, 5)],
                bAnswer: [(0.5, 0.5, 4), (1, 1.5, 5), (2.5, 1, 4), (4, 3, 2)]
            ),
            Theme(
                a: [(0.5, 0.5, 2), (1, 0.5, 4), (1.5, 2.5, 6), (5, 0.5, 5), (5.5, 2, 4)],
                answer: [(0.5, 0.5, 1), (1, 0.5, 2), (1.5, 2.5, 5), (5, 0.5, 4), (5.5, 2, 2)],
                close: [(0, 1, 2), (1, 0.5, 1), (1.5, 1.5, 2), (4, 3, 0)],
                b: [(0, 2, 7), (2.5, 0.5, 6), (3, 1, 5), (4.5, 0.5, 4), (5, 2.5, 6)],
                bAnswer: [(0, 2, 5), (2.5, 0.5, 4), (3, 1, 2), (4.5, 3, 4)]
            ),
        ],
        melodyOffset: 12
    )
}
