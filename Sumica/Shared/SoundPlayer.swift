import AVFAudio

/// 曲と効果音を鳴らす。音が出せない状況でも拍だけは進め、絵の動きは止めない
final class SoundPlayer {
    /// 曲・和音・効果音が重なっても割れない大きさ
    private static let volume: Float = 0.55

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Song.rate, channels: 1)
    private var loops: [AVAudioPlayerNode] = []
    private var effects: [AVAudioPlayerNode] = []
    private var nextEffect = 0

    private var layers: [AVAudioPCMBuffer] = []
    private var gains = [Float](repeating: 0, count: 5)
    private var levels = [Float](repeating: 0, count: 5)
    private var songStartedAt: Date?
    private var fade: Task<Void, Never>?
    private var loading: Task<Void, Never>?

    private var sounds: (pops: [AVAudioPCMBuffer], gather: AVAudioPCMBuffer?, burst: AVAudioPCMBuffer?, wipes: [AVAudioPCMBuffer]) = ([], nil, nil, [])
    private var lastPop = Date.distantPast
    private var lastWipe = Date.distantPast

    var isMuted = false { didSet { engine.mainMixerNode.outputVolume = isMuted ? 0 : Self.volume } }

    init() { loadSounds(key: 60) }

    /// 曲が始まってからの拍。鳴っていなければ nil
    var beat: Float? {
        songStartedAt.map { Float(Date().timeIntervalSince($0) / Song.secondsPerBeat) }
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
            for node in loops + effects {
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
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

    func startSong(seed: String, key: Int) {
        clearSong()
        loadSounds(key: key)
        songStartedAt = Date()
        // 自分の好きな曲をかけているなら、そちらを優先する
        guard !AVAudioSession.sharedInstance().isOtherAudioPlaying else { return }
        loading = Task {
            let song = await Task.detached(priority: .userInitiated) { Song.compose(seed: seed, key: key) }.value
            guard !Task.isCancelled else { return }
            layers = song.layers.compactMap(buffer)
            playLoops()
        }
    }

    private func playLoops() {
        guard layers.count == loops.count || loops.isEmpty, startEngine() else { return }
        let begin = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.1))
        for (node, layer) in zip(loops, layers) {
            node.stop()
            node.volume = 0
            node.scheduleBuffer(layer, at: nil, options: .loops)
            node.play(at: begin)
        }
        songStartedAt = Date().addingTimeInterval(0.1)
        levels = levels.map { _ in 0 }
        fadeLoops(over: 1.2)
    }

    func setGains(_ next: [Float]) {
        guard next != gains else { return }
        gains = next
        fadeLoops(over: 1.6)
    }

    /// ほかのアプリへ移って止められた曲を、鳴らし直す
    func resume() {
        if songStartedAt != nil, !layers.isEmpty, !engine.isRunning { playLoops() }
    }

    func stopSong() {
        guard songStartedAt != nil else { return }
        songStartedAt = nil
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
        songStartedAt = nil
        gains = gains.map { _ in 0 }
        levels = levels.map { _ in 0 }
    }
}
