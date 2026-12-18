//
//  TrayGenerator.swift
//  Block Blurst
//
//  Deals a tray of 3 pieces that is guaranteed to be placeable on the current
//  board (in some order, counting line clears between placements).
//
//  How a tray is chosen:
//   1. Draw 3 pieces at random using the fixed weights in `PieceCatalog`.
//      If the solver says they can all be placed, deal them.
//   2. If several draws in a row fail, fall back to smaller pieces:
//      only pieces of ≤4 cells, then ≤3, then ≤2, then single blocks.
//   3. Single blocks always work on any board the game can reach: a reachable
//      board never has a complete row, so every row has at least one empty
//      cell — at least 8 empty cells in total, enough for 3 single blocks.
//
//  Nothing here looks at the score, the turn number or the player's history.
//  The only filter applied to the random draw is "can this set be placed?".
//

import Foundation

nonisolated enum DealKind: String, Codable, Sendable {
    /// Drawn from the full weighted pool on the normal path.
    case random
    /// The full pool kept failing; drawn from a pool of smaller pieces.
    case fallback
    /// Nothing at all can be placed (only possible on an invalid board). Fair loss.
    case unplaceable
}

nonisolated enum TrayGenerator {
    static let traySize = 3

    struct Tier: Sendable {
        let maxCells: Int
        let attempts: Int
        let pool: [Shape]
        let totalWeight: Int

        init(maxCells: Int, attempts: Int) {
            self.maxCells = maxCells
            self.attempts = attempts
            self.pool = PieceCatalog.all.filter { $0.cellCount <= maxCells }
            self.totalWeight = pool.reduce(0) { $0 + $1.weight }
        }
    }

    /// Tier 0 is the normal draw; later tiers are the "smaller and simpler" fallbacks.
    static let tiers: [Tier] = [
        Tier(maxCells: .max, attempts: 30),
        Tier(maxCells: 4, attempts: 20),
        Tier(maxCells: 3, attempts: 20),
        Tier(maxCells: 2, attempts: 20),
        Tier(maxCells: 1, attempts: 1),
    ]

    struct Deal: Sendable {
        let shapes: [Shape]
        let kind: DealKind
        /// Which tier produced the tray (0 = normal draw).
        let tier: Int
        /// How many candidate trays were checked in total.
        let attempts: Int
    }

    static func deal(for board: UInt64, rng: inout SeededRNG) -> Deal {
        var attempts = 0
        for (index, tier) in tiers.enumerated() {
            for _ in 0..<tier.attempts {
                attempts += 1
                var shapes: [Shape] = []
                for _ in 0..<traySize { shapes.append(pick(from: tier, rng: &rng)) }
                if TraySolver.isSolvable(board: board, shapes: shapes) {
                    return Deal(shapes: shapes, kind: index == 0 ? .random : .fallback,
                                tier: index, attempts: attempts)
                }
            }
        }
        // Unreachable from any board produced by normal play (see header comment).
        // Deal something anyway; the game will register an immediate, fair game over.
        var shapes: [Shape] = []
        for _ in 0..<traySize { shapes.append(pick(from: tiers[0], rng: &rng)) }
        return Deal(shapes: shapes, kind: .unplaceable, tier: tiers.count, attempts: attempts)
    }

    static func pick(from tier: Tier, rng: inout SeededRNG) -> Shape {
        var roll = rng.int(below: tier.totalWeight)
        for shape in tier.pool {
            if roll < shape.weight { return shape }
            roll -= shape.weight
        }
        return tier.pool[tier.pool.count - 1]
    }
}
