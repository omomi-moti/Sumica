import Accelerate
import AVFAudio

/// 曲と効果音を鳴らす。音が出せない状況でも拍だけは進め、絵の動きは止めない
final class SoundPlayer {
    /// 曲と効果音が重なっても割れない大きさ
    private static let volume: Float = 0.7
    /// 5つの重なり（和音・リズム・低音・彩り・旋律）を置く、左右の位置
    private static let pans: [Float] = [-0.3, 0.12, 0, 0.42, -0.06]

    private let engine = AVAudioEngine()
    /// 曲と効果音を同じ部屋で鳴っているように聞かせる、控えめな残響
    private let reverb = AVAudioUnitReverb()
    private let room = AVAudioMixerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Instrument.rate, channels: 1)
    private var loops: [AVAudioPlayerNode] = []
    private var effects: [AVAudioPlayerNode] = []
    private var nextEffect = 0

    private var layers: [AVAudioPCMBuffer] = []
    private var gains = [Float](repeating: 0, count: 5)
    private var levels = [Float](repeating: 0, count: 5)
    /// 掃除を始めた時刻と、1拍の秒数。曲も絵の動きも、ここから拍を数える
    private var tempo: (startedAt: Date, secondsPerBeat: TimeInterval)?
    /// いまの `layers` の先頭が、曲の何フレーム目か
    private var origin = 0
    private var fade: Task<Void, Never>?
    private var loading: Task<Void, Never>?

    private var sounds: (pops: [AVAudioPCMBuffer], gather: AVAudioPCMBuffer?, burst: AVAudioPCMBuffer?, wipes: [AVAudioPCMBuffer]) = ([], nil, nil, [])
    private var lastPop = Date.distantPast
    private var lastWipe = Date.distantPast

    var isMuted = false { didSet { engine.mainMixerNode.outputVolume = isMuted ? 0 : Self.volume } }

    init() { loadSounds(key: 60) }

    /// 掃除を始めてからの拍。曲を止めたら nil
    var beat: Float? {
        tempo.map { Float(Date().timeIntervalSince($0.startedAt) / $0.secondsPerBeat) }
    }

    // MARK: - 準備

    private func loadSounds(key: Int) {
        Task {
            let made = await Task.detached(priority: .userInitiated) {
                CleaningSounds.compose(key: key, gatherSeconds: RoomStage.gatherSeconds)
            }.value
            sounds = (made.pops.compactMap(buffer), buffer(made.gather), buffer(made.burst), made.wipes.compactMap(buffer))
        }
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let format, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }

    private func startEngine() -> Bool {
        guard !engine.isRunning else { return true }
        // ambient なら消音スイッチに従い、ほかのアプリの音も止めない
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)
        if loops.isEmpty {
            loops = (0..<5).map { _ in AVAudioPlayerNode() }
            effects = (0..<8).map { _ in AVAudioPlayerNode() }
            reverb.loadFactoryPreset(.mediumRoom)
            reverb.wetDryMix = 14
            engine.attach(room)
            engine.attach(reverb)
            for node in loops + effects {
                engine.attach(node)
                engine.connect(node, to: room, format: format)
            }
            for (node, pan) in zip(loops, Self.pans) { node.pan = pan }
            let stereo = AVAudioFormat(standardFormatWithSampleRate: Instrument.rate, channels: 2)
            engine.connect(room, to: reverb, format: stereo)
            engine.connect(reverb, to: engine.mainMixerNode, format: stereo)
        }
        engine.mainMixerNode.outputVolume = isMuted ? 0 : Self.volume
        return (try? engine.start()) != nil
    }

    // MARK: - 効果音

    func play(_ event: StageEvent) {
        switch event {
        case .pop(let step):
            // 続けて綺麗になったときも、1つずつ聞こえる間隔をあける
            guard Date().timeIntervalSince(lastPop) > 0.045, !sounds.pops.isEmpty else { return }
            lastPop = Date()
            effect(sounds.pops[min(step, sounds.pops.count - 1)])
        case .gather: effect(sounds.gather)
        case .burst:
            effect(sounds.burst)
            stopSong()
        case .wipe:
            guard Date().timeIntervalSince(lastWipe) > 0.16 else { return }
            lastWipe = Date()
            effect(sounds.wipes.randomElement())
        case .tick, .land, .begin, .purr: break
        }
    }

    private func effect(_ buffer: AVAudioPCMBuffer?) {
        guard let buffer, startEngine() else { return }
        let node = effects[nextEffect]
        nextEffect = (nextEffect + 1) % effects.count
        node.scheduleBuffer(buffer, at: nil, options: .interrupts)
        node.play()
    }

    // MARK: - 曲

    /// `startedAt` は掃除を始めた時刻。途中から再開しても、その時刻から数えた所を鳴らす
    func startSong(_ mood: MusicMood, seed: String, key: Int, startedAt: Date) {
        clearSong()
        loadSounds(key: key)
        tempo = (startedAt, mood.secondsPerBeat)
        // 自分の好きな曲をかけているなら、そちらを優先する
        guard !AVAudioSession.sharedInstance().isOtherAudioPlaying else { return }
        loading = Task {
            var song = await Task.detached(priority: .userInitiated) { Song.compose(mood, seed: seed, key: key) }.value
            guard !Task.isCancelled else { return }
            // 1本ずつ移して捨て、同じ曲を二重に持たない
            while let layer = song.layers.popLast() { layers.append(contentsOf: [buffer(layer)].compactMap(\.self)) }
            layers.reverse()
            origin = 0
            playLoops()
        }
    }

    private func playLoops() {
        guard layers.count == loops.count || loops.isEmpty, startEngine(), let tempo else { return }
        let lead = 0.1, length = Int(layers[0].frameLength)
        let elapsed = max(0, Date().timeIntervalSince(tempo.startedAt)) + lead
        turn(to: Int((elapsed * Instrument.rate).rounded()) % length)
        let begin = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: lead))
        for (node, layer) in zip(loops, layers) {
            node.stop()
            node.volume = 0
            node.scheduleBuffer(layer, at: nil, options: .loops)
            node.play(at: begin)
        }
        levels = levels.map { _ in 0 }
        fadeLoops(over: 1.2)
    }

    /// 曲の `frame` から鳴り始めるよう、中身を回す。継ぎ目のない曲なので、どこから始めても同じようにつながる
    private func turn(to frame: Int) {
        let length = Int(layers[0].frameLength), shift = (frame - origin + length) % length
        guard shift > 0 else { return }
        for layer in layers {
            guard let samples = layer.floatChannelData?[0] else { continue }
            // 前後を別々に裏返してから全体を裏返すと、余分なメモリを使わずに回せる
            vDSP_vrvrs(samples, 1, vDSP_Length(shift))
            vDSP_vrvrs(samples + shift, 1, vDSP_Length(length - shift))
            vDSP_vrvrs(samples, 1, vDSP_Length(length))
        }
        origin = frame
    }

    func setGains(_ next: [Float]) {
        guard next != gains else { return }
        gains = next
        fadeLoops(over: 1.6)
    }

    /// ほかのアプリへ移って止められた曲を、鳴らし直す
    func resume() {
        if tempo != nil, !layers.isEmpty, !engine.isRunning { playLoops() }
    }

    func stopSong() {
        guard tempo != nil else { return }
        tempo = nil
        loading?.cancel()
        gains = gains.map { _ in 0 }
        fadeLoops(over: 0.5, thenClear: true)
    }

    private func fadeLoops(over seconds: Double, thenClear: Bool = false) {
        fade?.cancel()
        let from = levels, ticks = max(1, Int(seconds / 0.03))
        fade = Task {
            for tick in 1...ticks {
                for i in loops.indices {
                    levels[i] = from[i] + (gains[i] - from[i]) * Float(tick) / Float(ticks)
                    loops[i].volume = levels[i]
                }
                try? await Task.sleep(for: .milliseconds(30))
                if Task.isCancelled { return }
            }
            if thenClear { clearSong() }
        }
    }

    private func clearSong() {
        loading?.cancel()
        fade?.cancel()
        for node in loops { node.stop() }
        layers = []
        tempo = nil
        gains = gains.map { _ in 0 }
        levels = levels.map { _ in 0 }
    }
}
