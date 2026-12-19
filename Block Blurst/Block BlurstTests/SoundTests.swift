//
//  SoundTests.swift
//  Block BlurstTests
//
//  The synthesized sounds are clean (no clipping, gaps or NaNs). Set
//  TEST_RUNNER_SOUND_EXPORT_DIR to also write them out as WAV files for listening.
//

import Foundation
import Testing
@testable import Block_Blurst

struct SoundTests {
    private static let sounds: [(name: String, samples: [Float])] =
        (1...PieceCatalog.maxLinesInOneMove).map { ("combo-\($0)", Synth.combo(lines: $0)) } + [("blurst", Synth.blurst())]

    @Test func soundsAreCleanAndAudible() {
        for (name, samples) in Self.sounds {
            #expect(!samples.isEmpty, "\(name) is empty")
            #expect(samples.allSatisfy { $0.isFinite }, "\(name) has invalid samples")
            let peak = samples.map(abs).max() ?? 0
            #expect(peak > 0.4 && peak <= 1, "\(name) peak \(peak)")
        }
    }

    @Test func biggerCombosLastLonger() {
        let lengths = Self.sounds.map(\.samples.count)
        for i in 1..<PieceCatalog.maxLinesInOneMove { #expect(lengths[i] > lengths[i - 1]) }
        #expect(lengths.last! > lengths[PieceCatalog.maxLinesInOneMove - 1])
    }

    @Test func exportForListening() throws {
        guard let dir = ProcessInfo.processInfo.environment["SOUND_EXPORT_DIR"] else { return }
        for (name, samples) in Self.sounds {
            try Self.wav(samples).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).wav"))
        }
    }

    /// 16-bit mono PCM WAV.
    static func wav(_ samples: [Float], sampleRate: Double = Synth.sampleRate) -> Data {
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let rate = UInt32(sampleRate), bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(bytes)
        for s in samples { put(Int16(max(-1, min(1, s)) * 32_767)) }
        return data
    }
}
