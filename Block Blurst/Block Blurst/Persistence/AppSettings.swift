//
//  AppSettings.swift
//  Block Blurst
//
//  Player settings and the best score, kept in UserDefaults on this device.
//

import Foundation
import Observation

@Observable
final class AppSettings {
    private enum Key {
        static let startMode = "startMode"
        static let haptics = "hapticsEnabled"
        static let bestScore = "bestScore"
    }

    @ObservationIgnored private let defaults: UserDefaults

    /// Used when the next game starts. Changing it never interrupts the current game.
    var startMode: StartMode {
        didSet { defaults.set(startMode.rawValue, forKey: Key.startMode) }
    }

    var hapticsEnabled: Bool {
        didSet {
            defaults.set(hapticsEnabled, forKey: Key.haptics)
            Haptics.isEnabled = hapticsEnabled
        }
    }

    private(set) var bestScore: Int {
        didSet { defaults.set(bestScore, forKey: Key.bestScore) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        startMode = defaults.string(forKey: Key.startMode).flatMap(StartMode.init(rawValue:)) ?? .empty
        hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        bestScore = max(0, defaults.integer(forKey: Key.bestScore))
        Haptics.isEnabled = hapticsEnabled
    }

    /// Raises the best score if `score` beats it.
    func record(score: Int) {
        if score > bestScore { bestScore = score }
    }

    func resetBestScore() {
        bestScore = 0
    }
}
