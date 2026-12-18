//
//  SeededRNG.swift
//  Block Blurst
//
//  A small, fully deterministic random number generator (SplitMix64).
//  Its whole state is one UInt64, so it is trivial to save and restore,
//  and a game can be replayed exactly from its seed for debugging.
//

import Foundation

nonisolated struct SeededRNG: RandomNumberGenerator, Codable, Hashable, Sendable {
    /// The seed this generator started from (kept for debugging / reproduction).
    let seed: UInt64
    /// The current internal state. Saving and restoring this resumes the exact sequence.
    private(set) var state: UInt64

    init(seed: UInt64) {
        self.seed = seed
        self.state = seed
    }

    /// A fresh seed from the system's entropy source (only used when starting a new game).
    static func randomSeed() -> UInt64 {
        var system = SystemRandomNumberGenerator()
        return system.next()
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform integer in `0..<upperBound`, without modulo bias (Lemire's method).
    /// Implemented here rather than using `Int.random(in:using:)` so that results
    /// can never change between Swift standard library versions.
    mutating func int(below upperBound: Int) -> Int {
        precondition(upperBound > 0, "upperBound must be positive")
        let bound = UInt64(upperBound)
        var product = next().multipliedFullWidth(by: bound)
        if product.low < bound {
            let threshold = (0 &- bound) % bound
            while product.low < threshold {
                product = next().multipliedFullWidth(by: bound)
            }
        }
        return Int(product.high)
    }

    /// Fisher–Yates shuffle driven by this generator.
    mutating func shuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, to: 0, by: -1) {
            let j = int(below: i + 1)
            array.swapAt(i, j)
        }
    }
}
