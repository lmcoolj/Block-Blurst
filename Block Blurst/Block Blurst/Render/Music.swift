//
//  Music.swift
//  Block Blurst
//
//  The music for Block Drop: our own chiptune arrangement of "Korobeiniki", a Russian folk
//  song in the public domain. It's written as notes below and synthesized when it's first
//  needed, so there are no audio files. It loops without a gap and speeds up with the
//  level. It plays even with the phone in silent mode (its own switch turns it off), but
//  stays quiet if the player is already listening to something.
//

import AVFoundation
import UIKit

final class Music {
    static let shared = Music()

    /// Mirrors the Music setting. Takes effect at once, even mid-game.
    static var isEnabled = true { didSet { if isEnabled != oldValue { shared.update() } } }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let tempo = AVAudioUnitTimePitch()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Tune.sampleRate, channels: 1)!
    private var loop: AVAudioPCMBuffer?
    private var isSetUp = false
    /// A game wants music right now.
    private var wanted = false
    private var scheduled = false

    private init() {}

    func play() {
        wanted = true
        prepare()
        update()
    }

    func pause() {
        wanted = false
        update()
    }

    /// Next `play` starts from the top.
    func rewind() {
        player.stop()
        scheduled = false
    }

    /// 6% faster per level, up to 1.6×. The pitch stays the same.
    func setLevel(_ level: Int) {
        tempo.rate = Float(min(1.6, 1 + 0.06 * Double(level - 1)))
    }

    private func prepare() {
        guard !isSetUp else { return }
        isSetUp = true
        engine.attach(player)
        engine.attach(tempo)
        engine.connect(player, to: tempo, format: format)
        engine.connect(tempo, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.45
        let center = NotificationCenter.default
        // Headphones plugged in, or a phone call ended: carry on if a game still wants music.
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification,
                     UIApplication.didBecomeActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        Task.detached(priority: .userInitiated) {
            let samples = Tune.render()
            await MainActor.run {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: self.format, frameCapacity: AVAudioFrameCount(samples.count)),
                      let channel = buffer.floatChannelData?[0] else { return }
                buffer.frameLength = AVAudioFrameCount(samples.count)
                samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
                self.loop = buffer
                self.update()
            }
        }
    }

    private func update() {
        let othersPlaying = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        guard wanted, Self.isEnabled, !othersPlaying, let loop else {
            if player.isPlaying { player.pause() }
            if engine.isRunning { engine.pause() }
            setSession(.ambient)
            return
        }
        setSession(.playback)
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setActive(true)
            try? engine.start()
        }
        guard engine.isRunning else { return }
        if !scheduled {
            scheduled = true
            player.scheduleBuffer(loop, at: nil, options: .loops)
        }
        if !player.isPlaying { player.play() }
    }
}

extension Music {
    /// `.playback` ignores the silent switch, so it's only used while music plays. The rest of
    /// the app stays `.ambient`, which respects it. Either way, other apps' audio carries on.
    private func setSession(_ category: AVAudioSession.Category) {
        let session = AVAudioSession.sharedInstance()
        guard session.category != category else { return }
        try? session.setCategory(category, mode: .default, options: .mixWithOthers)
    }
}

/// The tune itself, and a tiny four-voice chip synthesizer: a lead, a soft echo of broken
/// chords, a bass, and drums.
nonisolated enum Tune {
    static let sampleRate: Double = 22_050
    static let beatsPerMinute: Double = 144
    /// Seconds per eighth note, the grid everything is written on.
    static let step = 60 / beatsPerMinute / 2

    /// One bar: eight eighth notes of melody ("-" holds the last note, "." rests), and its chord.
    private typealias Bar = (melody: String, chord: [String])

    private static let e = ["E2", "E4", "G#4", "B4"], aMinor = ["A2", "E4", "A4", "C5"]
    private static let c = ["C3", "E4", "G4", "C5"], dMinor = ["D3", "D4", "F4", "A4"]
    private static let f = ["F2", "F4", "A4", "C5"], g = ["G2", "D4", "G4", "B4"]

    private static let bars: [Bar] = {
        // "Korobeiniki", a Russian folk song from the 1800s (public domain).
        let song: [Bar] = [
            ("E5 - B4 C5 D5 - C5 B4", e), ("A4 - A4 C5 E5 - D5 C5", aMinor),
            ("B4 - - C5 D5 - E5 -", e), ("C5 - A4 - A4 - . .", aMinor),
            (". D5 - F5 A5 - G5 F5", dMinor), ("E5 - - C5 E5 - D5 C5", c),
            ("B4 - B4 C5 D5 - E5 -", e), ("C5 - A4 - A4 - . .", aMinor),
        ]
        // An interlude of our own between verses.
        let interlude: [Bar] = [
            ("A4 C5 E5 A5 . G5 E5 .", aMinor), ("F5 . E5 C5 . A4 C5 .", f),
            ("D5 F5 A5 . G5 F5 D5 .", dMinor), ("G5 - F5 - D5 - B4 .", g),
            ("A4 C5 E5 A5 . G5 E5 .", aMinor), ("F5 . E5 C5 . A4 C5 .", f),
            ("D5 F5 A5 . G5 F5 D5 .", dMinor), ("E5 - D5 - B4 - G#4 .", e),
        ]
        return song + song + interlude
    }()

    static var duration: Double { Double(bars.count * 8) * step }

    static func render() -> [Float] {
        var mix = [Float](repeating: 0, count: Int(duration * sampleRate))

        /// Adds a voice. Anything that rings past the end wraps to the start, so the loop is seamless.
        func add(at start: Double, length: Double, _ voice: (Double) -> Double) {
            let first = Int(start * sampleRate)
            for i in 0..<Int(length * sampleRate) {
                mix[(first + i) % mix.count] += Float(voice(Double(i) / sampleRate))
            }
        }
        /// Square-ish wave from its first few harmonics: bright, without harsh aliasing.
        func square(_ phase: Double) -> Double {
            let p = 2 * Double.pi * phase
            return sin(p) + sin(3 * p) / 3 + sin(5 * p) / 5
        }
        func triangle(_ phase: Double) -> Double { 4 * abs(phase - (phase + 0.5).rounded(.down)) - 1 }

        var rng = SeededRNG(seed: 11)
        for (b, bar) in bars.enumerated() {
            let barStart = Double(b * 8) * step
            let notes = bar.melody.split(separator: " ")

            // Lead
            for (i, note) in notes.enumerated() where note != "." && note != "-" {
                let held = notes[(i + 1)...].prefix { $0 == "-" }.count + 1
                let length = step * Double(held) * 0.92, frequency = pitch(String(note))
                add(at: barStart + Double(i) * step, length: length) { t in
                    let envelope = min(1, t / 0.005) * min(1, (length - t) / 0.03) * (0.65 + 0.35 * exp(-t * 9))
                    let vibrato = t > 0.18 ? 0.003 * sin(2 * .pi * 6 * t) : 0
                    return 0.26 * envelope * square(frequency * t * (1 + vibrato / 4))
                }
            }
            // Broken chords, sixteenths
            for i in 0..<16 {
                let frequency = pitch(bar.chord[1 + [0, 1, 2, 1][i % 4]])
                let length = step * 0.48
                add(at: barStart + Double(i) * step / 2, length: length) { t in
                    0.07 * min(1, t / 0.003) * exp(-t * 16) * square(frequency * t)
                }
            }
            // Bass, jumping an octave on the offbeats
            let root = pitch(bar.chord[0])
            for i in 0..<8 {
                let frequency = i % 2 == 0 ? root : root * 2
                let length = step * 0.8
                add(at: barStart + Double(i) * step, length: length) { t in
                    0.34 * min(1, t / 0.004) * min(1, (length - t) / 0.02) * triangle(frequency * t)
                }
            }
            // Drums: kick on 1 and 3, snare on 2 and 4, a light hat on every offbeat
            for i in 0..<8 {
                let at = barStart + Double(i) * step
                if i % 4 == 0 {
                    add(at: at, length: 0.14) { t in 0.5 * exp(-t * 26) * sin(2 * .pi * (48 * t + 5 * (1 - exp(-t * 34)))) }
                } else if i % 4 == 2 {
                    add(at: at, length: 0.12) { t in 0.16 * exp(-t * 30) * Double.random(in: -1...1, using: &rng) }
                } else {
                    add(at: at, length: 0.03) { t in 0.06 * exp(-t * 120) * Double.random(in: -1...1, using: &rng) }
                }
            }
        }
        let loudest = mix.map(abs).max() ?? 1
        return mix.map { $0 * 0.9 / loudest }
    }

    /// "A#4" → frequency in hertz.
    private static func pitch(_ name: String) -> Double {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let semitone = names.firstIndex(of: String(name.dropLast()))!, octave = Int(String(name.last!))!
        return 440 * pow(2, Double(semitone - 9 + (octave - 4) * 12) / 12)
    }
}
