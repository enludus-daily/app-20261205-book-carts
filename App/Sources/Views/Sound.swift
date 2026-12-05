import AVFoundation

/// 効果音（端末の中で作る。録音したファイルは持たない）。
/// 閉館後の図書館：じゅうたんの足音、台車の車輪のゴロ、重い台車が滑るゴロゴロ…コトン、
/// 本を棚へ差すトン＋ランプのチン、壁にぶつかるコツ、詰んだときの低い音、片付いたときのオルゴール。
/// 消音スイッチに従い、ほかのアプリの音と混ぜる（.ambient）
@MainActor
final class Sound {
    static let shared = Sound()

    enum Cue: Hashable { case tap, step, roll, slide, bump, shelve, undo, stuck, clear, night }

    static func play(_ cue: Cue, on: Bool) { shared.play(cue, on: on) }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var nextPlayer = 0
    private var prepared = false
    private let rate = 44_100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)

    /// 音量の段階：足音 0.18・押す 0.3・滑る 0.4・棚 0.55・詰み 0.6・片付く 0.75
    private func volume(_ cue: Cue) -> Float {
        switch cue {
        case .step: 0.18
        case .tap, .undo, .bump: 0.3
        case .roll: 0.32
        case .slide: 0.4
        case .shelve: 0.55
        case .stuck: 0.6
        case .clear, .night: 0.75
        }
    }

    private func prepare() -> Bool {
        if prepared { return engine.isRunning || ((try? engine.start()) != nil) }
        guard let format else { return false }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        prepared = true
        return (try? engine.start()) != nil
    }

    func play(_ cue: Cue, on: Bool) {
        guard on, prepare(), engine.isRunning else { return }
        let buffer: AVAudioPCMBuffer
        if let b = buffers[cue] {
            buffer = b
        } else {
            guard let b = make(cue) else { return }
            buffers[cue] = b
            buffer = b
        }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.volume = volume(cue)
        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    private struct Tone {
        var freq: Double
        var amp: Double
        var decay: Double
        var delay: Double = 0
        var glide: Double? = nil
    }

    private func make(_ cue: Cue) -> AVAudioPCMBuffer? {
        switch cue {
        case .tap:
            // 木の机をたたくコトッ
            return render(0.08, noise: 0.03, noiseDecay: 120, tones: [Tone(freq: 520, amp: 0.14, decay: 60), Tone(freq: 1040, amp: 0.05, decay: 80)])
        case .step:
            // じゅうたんの足音（こもった雑音）
            return render(0.07, noise: 0.06, noiseDecay: 90, tones: [Tone(freq: 120, amp: 0.08, decay: 60)])
        case .roll:
            // 車輪のゴロ
            return render(0.18, noise: 0.05, noiseDecay: 18, tones: [Tone(freq: 95, amp: 0.16, decay: 14), Tone(freq: 190, amp: 0.05, decay: 20)])
        case .slide:
            // 重い台車が滑るゴロゴロ…コトン
            return render(0.6, noise: 0.07, noiseDecay: 4, tones: [Tone(freq: 80, amp: 0.15, decay: 4, glide: 60), Tone(freq: 420, amp: 0.1, decay: 30, delay: 0.42)])
        case .bump:
            return render(0.1, noise: 0.03, noiseDecay: 60, tones: [Tone(freq: 210, amp: 0.15, decay: 45)])
        case .shelve:
            // 本を差すトン＋読書ランプのチン
            return render(0.9, noise: 0.04, noiseDecay: 50, tones: [Tone(freq: 300, amp: 0.15, decay: 30), Tone(freq: 1568, amp: 0.09, decay: 4, delay: 0.1), Tone(freq: 2349, amp: 0.04, decay: 5, delay: 0.1)])
        case .undo:
            return render(0.12, noise: 0.02, noiseDecay: 80, tones: [Tone(freq: 660, amp: 0.08, decay: 30, glide: 440)])
        case .stuck:
            let notes = [196.0, 185.0]
            return render(0.9, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.14, decay: 3.5, delay: Double(i) * 0.22) })
        case .clear:
            // オルゴールの 3 音
            let notes = [1047.0, 1319.0, 1568.0]
            return render(1.4, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.12, decay: 3, delay: Double(i) * 0.12) })
        case .night:
            // 夜の終わり：下りてくる 5 音
            let notes = [1568.0, 1319.0, 1175.0, 988.0, 784.0]
            return render(2.0, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.11, decay: 2.2, delay: Double(i) * 0.18) })
        }
    }

    private func render(_ seconds: Double, noise: Double, noiseDecay: Double = 60, tones: [Tone]) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let frames = AVAudioFrameCount(seconds * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var rng = SeededRandom(seed: 27)
        var phases = Array(repeating: 0.0, count: tones.count)
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            var v = 0.0
            for (k, p) in tones.enumerated() where t >= p.delay {
                let local = t - p.delay
                var f = p.freq
                if let to = p.glide {
                    let x = min(1, local / max(0.01, seconds - p.delay))
                    f = p.freq + (to - p.freq) * x
                }
                phases[k] += 2 * .pi * f / rate
                let attack = min(1, local / 0.003)
                v += sin(phases[k]) * p.amp * exp(-local * p.decay) * attack
            }
            if noise > 0 {
                v += (rng.double() * 2 - 1) * noise * exp(-t * noiseDecay)
            }
            let tail = min(1, (seconds - t) / 0.01)
            data[i] = Float(max(-1, min(1, v * tail)))
        }
        return buffer
    }
}
