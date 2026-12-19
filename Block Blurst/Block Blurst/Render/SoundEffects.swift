//
//  SoundEffects.swift
//  Block Blurst
//
//  Original sound effects, synthesized in code when the app starts: no audio files.
//  Line clears ring a bell-like chime; combos climb a pentatonic scale with one note per
//  line and land on a chord; a BLOCK BLURST gets a boom, a rising run, a big shimmering
//  chord and sparkles. Played with AVAudioEngine using the ambient audio session, so the
//  sounds mix with the player's music and stay quiet when the ring/silent switch is on.
//

import AVFoundation

final class SoundEffects {
    static let shared = SoundEffects()

    /// Mirrors the Sound setting.
    static var isEnabled = true

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var combos: [Int: AVAudioPCMBuffer] = [:]
    private var blurstBuffer: AVAudioPCMBuffer?
    private var arcade: [ArcadeSound: AVAudioPCMBuffer] = [:]
    private var isSetUp = false

    private init() {}

    /// Builds the sounds in the background so the first clear plays without a hitch.
    func prepare() {
        guard !isSetUp else { return }
        isSetUp = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)

        for _ in 0..<4 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = 0.8
        engine.prepare()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startEngine() }
        }

        Task.detached(priority: .utility) {
            let comboSamples = (1...PieceCatalog.maxLinesInOneMove).map { (lines: $0, samples: Synth.combo(lines: $0)) }
            let blurstSamples = Synth.blurst()
            let arcadeSamples = ArcadeSound.allCases.map { (sound: $0, samples: Synth.arcade($0)) }
            await MainActor.run {
                for (lines, samples) in comboSamples { self.combos[lines] = self.buffer(samples) }
                self.blurstBuffer = self.buffer(blurstSamples)
                for (sound, samples) in arcadeSamples { self.arcade[sound] = self.buffer(samples) }
            }
        }
    }

    /// Lines cleared by one move: a chime for one line, a climbing run for a combo.
    func cleared(lines: Int) {
        guard lines > 0 else { return }
        play(combos[min(lines, PieceCatalog.maxLinesInOneMove)])
    }

    func blurst() {
        play(blurstBuffer)
    }

    func play(_ sound: ArcadeSound) {
        play(arcade[sound])
    }

    private func play(_ buffer: AVAudioPCMBuffer?) {
        guard Self.isEnabled, let buffer else { return }
        startEngine()
        guard engine.isRunning else { return }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }

    private func startEngine() {
        guard isSetUp, !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}

/// Sounds for Block Drop and Sand Blurst.
nonisolated enum ArcadeSound: CaseIterable, Sendable {
    case turn, land, levelUp, pour, sandClear, gameOver
}

/// The synthesizer: sums simple voices into a sample array.
nonisolated enum Synth {
    static let sampleRate: Double = 44_100

    /// C major pentatonic from C5 upwards, in semitones.
    private static let scale = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26, 28]
    private static func pitch(_ semitones: Int, base: Double = 523.25) -> Double {
        base * pow(2, Double(semitones) / 12)
    }

    static func combo(lines: Int) -> [Float] {
        var mix = Mix(seconds: 0.35 + 0.07 * Double(lines) + 0.6)
        if lines == 1 {
            mix.bell(pitch(7), at: 0, length: 0.45, volume: 0.5)
            mix.bell(pitch(12), at: 0.06, length: 0.5, volume: 0.35)
            return mix.normalized(peak: 0.55)
        }
        // One note per line, climbing faster than it walks, starting higher for bigger combos.
        let step = 0.065
        let start = lines - 2
        for i in 0..<lines {
            mix.bell(pitch(scale[start + i]), at: step * Double(i), length: 0.3, volume: 0.45)
        }
        // Land on a chord built on the last note, fuller as the combo grows.
        let landing = step * Double(lines)
        let root = scale[start + lines - 1]
        mix.bell(pitch(root), at: landing, length: 0.7, volume: 0.5)
        mix.bell(pitch(root + 4), at: landing, length: 0.65, volume: 0.3)
        if lines >= 3 { mix.bell(pitch(root + 7), at: landing, length: 0.65, volume: 0.28) }
        if lines >= 4 { mix.bell(pitch(root - 12), at: landing, length: 0.8, volume: 0.35) }
        if lines >= 5 { mix.bell(pitch(root + 12), at: landing + 0.03, length: 0.6, volume: 0.22) }
        mix.noiseSweep(at: 0, length: landing + 0.1, volume: 0.04 + 0.015 * Double(lines))
        return mix.normalized(peak: Float(min(0.9, 0.55 + 0.06 * Double(lines))))
    }

    static func arcade(_ sound: ArcadeSound) -> [Float] {
        var mix: Mix
        switch sound {
        case .turn:
            mix = Mix(seconds: 0.09)
            mix.bell(pitch(9), at: 0, length: 0.08, volume: 1)
            return mix.normalized(peak: 0.16)
        case .land:
            mix = Mix(seconds: 0.2)
            mix.boom(at: 0, length: 0.18, volume: 1)
            return mix.normalized(peak: 0.5)
        case .levelUp:
            mix = Mix(seconds: 0.9)
            for (i, note) in [0, 4, 7, 12].enumerated() {
                mix.bell(pitch(note), at: 0.08 * Double(i), length: 0.5, volume: 0.5)
            }
            return mix.normalized(peak: 0.6)
        case .pour:
            mix = Mix(seconds: 0.4)
            mix.noiseSweep(at: 0, length: 0.38, volume: 1)
            return mix.normalized(peak: 0.2)
        case .sandClear:
            mix = Mix(seconds: 1.5)
            mix.noiseSweep(at: 0, length: 0.9, volume: 0.35)
            for (i, note) in [0, 7, 12, 16, 19].enumerated() {
                mix.bell(pitch(note), at: 0.07 * Double(i), length: 0.8, volume: 0.4)
            }
            return mix.normalized(peak: 0.7)
        case .gameOver:
            mix = Mix(seconds: 1.4)
            for (i, note) in [7, 4, 0, -5].enumerated() {
                mix.bell(pitch(note, base: 261.63), at: 0.16 * Double(i), length: 0.7, volume: 0.5)
            }
            return mix.normalized(peak: 0.5)
        }
    }

    /// Timed to the BLOCK BLURST haptics: a 0.75 s run up, then the big hit at 0.8 s.
    static func blurst() -> [Float] {
        var mix = Mix(seconds: 3.2)
        mix.boom(at: 0, length: 0.9, volume: 0.9)
        mix.noiseSweep(at: 0, length: 0.8, volume: 0.12)
        for i in 0..<13 {   // the run up the scale
            mix.bell(pitch(scale[i], base: 261.63), at: 0.058 * Double(i), length: 0.25, volume: 0.32)
        }
        // The landing: a bright, slightly detuned C major chord over a deep boom.
        let hit = 0.8
        mix.boom(at: hit, length: 1.4, volume: 1)
        for (semis, volume) in [(-12, 0.45), (0, 0.5), (4, 0.4), (7, 0.4), (12, 0.35), (16, 0.22)] {
            mix.pad(pitch(semis), at: hit, length: 2.2, volume: volume)
            mix.bell(pitch(semis), at: hit, length: 1.2, volume: volume * 0.6)
        }
        // Sparkles: quick high pings scattered over the chord (fixed pattern, so it's the same every time).
        var rng = SeededRNG(seed: 0xB1_0C_B1_52)
        for _ in 0..<26 {
            let time = hit + Double.random(in: 0...1.8, using: &rng)
            let note = scale[Int.random(in: 5..<scale.count, using: &rng)]
            mix.bell(pitch(note + 12), at: time, length: 0.18, volume: Double.random(in: 0.08...0.18, using: &rng))
        }
        return mix.normalized(peak: 0.95)
    }

    /// A buffer of samples that voices are added into.
    struct Mix {
        var samples: [Float]

        init(seconds: Double) {
            samples = Array(repeating: 0, count: Int(seconds * Synth.sampleRate))
        }

        /// A struck bell or marimba-like tone: a few harmonics with a fast attack and a decay.
        mutating func bell(_ frequency: Double, at start: Double, length: Double, volume: Double) {
            add(at: start, length: length) { t in
                let attack = min(1, t / 0.004)
                let decay = exp(-t * 5 / length)
                let phase = 2 * Double.pi * frequency * t
                let tone = sin(phase) + 0.35 * sin(2 * phase) * exp(-t * 12) + 0.12 * sin(3.01 * phase) * exp(-t * 20)
                return volume * attack * decay * tone
            }
        }

        /// A soft held chord voice with a little vibrato and a slow fade.
        mutating func pad(_ frequency: Double, at start: Double, length: Double, volume: Double) {
            add(at: start, length: length) { t in
                let attack = min(1, t / 0.03)
                let release = min(1, (length - t) / 0.8)
                let vibrato = 1 + 0.004 * sin(2 * Double.pi * 5.5 * t)
                let phase = 2 * Double.pi * frequency * vibrato * t
                let detuned = 2 * Double.pi * frequency * 1.003 * t
                return volume * 0.5 * attack * release * (sin(phase) + sin(detuned) + 0.2 * sin(2 * phase))
            }
        }

        /// A deep thump that drops in pitch.
        mutating func boom(at start: Double, length: Double, volume: Double) {
            var phase = 0.0
            add(at: start, length: length) { t in
                let frequency = 45 + 70 * exp(-t * 9)
                phase += 2 * Double.pi * frequency / Synth.sampleRate
                return volume * min(1, t / 0.003) * exp(-t * 4.5 / length) * sin(phase)
            }
        }

        /// A rising airy whoosh: noise through a one-pole filter that opens up over time.
        mutating func noiseSweep(at start: Double, length: Double, volume: Double) {
            var rng = SeededRNG(seed: 7)
            var low = 0.0
            add(at: start, length: length) { t in
                let progress = t / length
                let noise = Double.random(in: -1...1, using: &rng)
                low += (0.05 + 0.5 * progress) * (noise - low)
                let envelope = sin(Double.pi * progress)
                return volume * envelope * low
            }
        }

        private mutating func add(at start: Double, length: Double, _ voice: (Double) -> Double) {
            let first = Int(start * Synth.sampleRate)
            let count = Int(length * Synth.sampleRate)
            guard first < samples.count else { return }
            for i in 0..<min(count, samples.count - first) {
                samples[first + i] += Float(voice(Double(i) / Synth.sampleRate))
            }
        }

        /// Scaled so the loudest sample hits `peak`, with a short fade-out at the end.
        func normalized(peak: Float) -> [Float] {
            let loudest = samples.map(abs).max() ?? 0
            guard loudest > 0 else { return samples }
            var out = samples.map { $0 * peak / loudest }
            let fade = min(out.count, Int(0.02 * Synth.sampleRate))
            for i in 0..<fade { out[out.count - 1 - i] *= Float(i) / Float(fade) }
            return out
        }
    }
}
