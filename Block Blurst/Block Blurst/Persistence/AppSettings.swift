//
//  AppSettings.swift
//  Block Blurst
//
//  Player settings and the best score, kept in UserDefaults on this device.
//

import Foundation
import Observation

/// How the board and tray are arranged on iPad. iPhone always stacks them.
enum BoardLayout: String, CaseIterable, Sendable {
    /// Side by side when the window is wider than tall, stacked otherwise.
    case automatic
    /// Board on top, tray underneath.
    case stacked
    /// Board on the left, score and tray in a column on the right.
    case sideBySide
}

/// Light or dark colors.
enum Appearance: String, CaseIterable, Sendable {
    /// Follows the device.
    case automatic
    case light
    case dark
}

@Observable
final class AppSettings {
    private enum Key {
        static let startMode = "startMode"
        static let haptics = "hapticsEnabled"
        static let sound = "soundEnabled"
        static let music = "musicEnabled"
        static let selectedGame = "selectedGame"
        static let appearance = "appearance"
        static let bestScore = "bestScore"
        static let dropBest = "bestScore.drop"
        static let sandBest = "bestScore.sand"
        static let boardLayout = "boardLayout"
        static let dragSensitivity = "dragSensitivity"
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

    var soundEnabled: Bool {
        didSet {
            defaults.set(soundEnabled, forKey: Key.sound)
            SoundEffects.isEnabled = soundEnabled
        }
    }

    /// Music in Block Drop.
    var musicEnabled: Bool {
        didSet {
            defaults.set(musicEnabled, forKey: Key.music)
            Music.isEnabled = musicEnabled
        }
    }

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    /// The game picked on the main menu.
    var selectedGame: GameKind {
        didSet { defaults.set(selectedGame.rawValue, forKey: Key.selectedGame) }
    }

    /// iPad only: how the board and tray are arranged.
    var boardLayout: BoardLayout {
        didSet { defaults.set(boardLayout.rawValue, forKey: Key.boardLayout) }
    }

    /// Drag sensitivity step, 0 (pieces follow the finger 1:1) to `maxDragSensitivity`.
    /// Defaults to 1.25× until the player picks something else.
    var dragSensitivity: Int {
        didSet {
            let clamped = min(max(dragSensitivity, 0), Self.maxDragSensitivity)
            if clamped != dragSensitivity { dragSensitivity = clamped; return }
            defaults.set(dragSensitivity, forKey: Key.dragSensitivity)
        }
    }

    static let maxDragSensitivity = 4
    /// 1.25×: a little help reaching across the board, still close to the finger.
    static let defaultDragSensitivity = 1

    /// How far a piece moves per point of finger movement: 1× up to 2× in steps of 0.25.
    var dragMultiplier: Double { 1 + Double(dragSensitivity) * 0.25 }

    private(set) var bestScore: Int {
        didSet { defaults.set(bestScore, forKey: Key.bestScore) }
    }

    private(set) var dropBest: Int {
        didSet { defaults.set(dropBest, forKey: Key.dropBest) }
    }

    private(set) var sandBest: Int {
        didSet { defaults.set(sandBest, forKey: Key.sandBest) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        startMode = defaults.string(forKey: Key.startMode).flatMap(StartMode.init(rawValue:)) ?? .empty
        hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        soundEnabled = defaults.object(forKey: Key.sound) as? Bool ?? true
        musicEnabled = defaults.object(forKey: Key.music) as? Bool ?? true
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .automatic
        selectedGame = defaults.string(forKey: Key.selectedGame).flatMap(GameKind.init(rawValue:)) ?? .blurst
        bestScore = max(0, defaults.integer(forKey: Key.bestScore))
        dropBest = max(0, defaults.integer(forKey: Key.dropBest))
        sandBest = max(0, defaults.integer(forKey: Key.sandBest))
        dragSensitivity = min(max(defaults.object(forKey: Key.dragSensitivity) as? Int ?? Self.defaultDragSensitivity, 0),
                              Self.maxDragSensitivity)
        boardLayout = defaults.string(forKey: Key.boardLayout).flatMap(BoardLayout.init(rawValue:)) ?? .automatic
        Haptics.isEnabled = hapticsEnabled
        SoundEffects.isEnabled = soundEnabled
        Music.isEnabled = musicEnabled
    }

    /// Raises the best score if `score` beats it.
    func record(score: Int) {
        if score > bestScore { bestScore = score }
    }

    func resetBestScore() {
        bestScore = 0
    }

    // MARK: Per game

    func best(for kind: GameKind) -> Int {
        switch kind {
        case .blurst: bestScore
        case .drop: dropBest
        case .sand: sandBest
        }
    }

    func record(score: Int, for kind: GameKind) {
        guard score > best(for: kind) else { return }
        setBest(score, for: kind)
    }

    func resetBest(for kind: GameKind) { setBest(0, for: kind) }

    private func setBest(_ value: Int, for kind: GameKind) {
        switch kind {
        case .blurst: bestScore = value
        case .drop: dropBest = value
        case .sand: sandBest = value
        }
    }
}
