//
//  GameKind.swift
//  Block Blurst
//
//  The games in the app, as offered by the game selector on the main menu.
//

import Foundation

nonisolated enum GameKind: String, CaseIterable, Codable, Sendable {
    /// The 8×8 puzzle: drag pieces from a tray.
    case blurst
    /// Falling blocks: steer, turn and stack them to fill rows.
    case drop
    /// Falling blocks that crumble into sand: join a color from wall to wall.
    case sand

    var title: String {
        switch self {
        case .blurst: "Block Blurst"
        case .drop: "Block Drop"
        case .sand: "Sand Blurst"
        }
    }

    var tagline: String {
        switch self {
        case .blurst: "Fit the blocks. Fill the lines."
        case .drop: "Steer them down. Stack them tight."
        case .sand: "Join one color from wall to wall."
        }
    }
}
