//
//  SimulationTests.swift
//  Block BlurstTests
//
//  Plays thousands of complete games with simple bots and checks the fairness
//  promise on every single tray that gets dealt:
//    • the fast solver says it can be placed,
//    • an independent reference solver agrees,
//    • and no game ever ends on a freshly dealt, untouched tray.
//  Prints a report; set TEST_RUNNER_SIM_REPORT_PATH to also save it to a file.
//

import Foundation
import Testing
@testable import Block_Blurst

private enum Bot: String {
    /// Picks uniformly among all legal moves. Plays badly, so boards get messy.
    case random
    /// Prefers clearing lines and avoiding isolated holes. Survives much longer.
    case greedy
}

private struct SimTotals {
    var games = 0
    var moves = 0
    var deals = 0
    var fallbackDeals = 0
    var unplaceableDeals = 0
    var unsolvableDeals = 0          // must stay 0
    var referenceDisagreements = 0   // must stay 0
    var gameOverOnFreshTray = 0      // must stay 0
    var scores: [Int] = []
    var dealNanos: [Int64] = []
}

struct SimulationTests {
    @Test(.timeLimit(.minutes(10)))
    func manyGamesNeverDealAnImpossibleTray() {
        var totals: [Bot: SimTotals] = [:]
        let plan: [(Bot, Int)] = [(.random, 5_000), (.greedy, 1_000)]
        let started = Date()

        for (bot, count) in plan {
            var t = SimTotals()
            for g in 0..<count {
                let seed = UInt64(g) &* 0x9E37_79B9_7F4A_7C15 &+ (bot == .random ? 1 : 2)
                let mode: StartMode = g % 4 == 3 ? .partlyFilled : .empty
                play(seed: seed, mode: mode, bot: bot, into: &t)
            }
            totals[bot] = t

            #expect(t.unsolvableDeals == 0)
            #expect(t.referenceDisagreements == 0)
            #expect(t.gameOverOnFreshTray == 0)
            #expect(t.unplaceableDeals == 0)
        }

        printReport(totals, plan: plan, seconds: Date().timeIntervalSince(started))
    }

    private func play(seed: UInt64, mode: StartMode, bot: Bot, into t: inout SimTotals) {
        var game = Game(seed: seed, startMode: mode)
        var botRNG = SeededRNG(seed: ~seed)
        t.games += 1
        verifyDeal(game, into: &t)

        var moves = 0
        while !game.isOver && moves < 3_000 {
            let options = legalMoves(game)
            guard !options.isEmpty else {
                Issue.record("Game not over but no legal moves (seed \(seed))")
                break
            }
            let move = bot == .random ? options[botRNG.int(below: options.count)]
                                      : bestGreedyMove(game, options, rng: &botRNG)

            let clock = ContinuousClock()
            var result: MoveResult?
            let elapsed = clock.measure { result = game.place(slot: move.slot, at: move.origin) }
            guard let result else {
                Issue.record("Legal move rejected (seed \(seed))")
                break
            }
            moves += 1

            if result.dealtNewTray {
                let c = elapsed.components
                t.dealNanos.append(c.seconds * 1_000_000_000 + c.attoseconds / 1_000_000_000)
                verifyDeal(game, into: &t)
            }
        }
        t.moves += moves
        t.scores.append(game.score)
    }

    private func verifyDeal(_ game: Game, into t: inout SimTotals) {
        t.deals += 1
        switch game.lastDealKind {
        case .random: break
        case .fallback: t.fallbackDeals += 1
        case .unplaceable: t.unplaceableDeals += 1
        }
        let shapes = game.tray.compactMap { $0?.shape }
        #expect(shapes.count == 3)
        let fast = TraySolver.isSolvable(board: game.board.mask, shapes: shapes)
        let slow = referenceSolvable(game.board, shapes)
        if !fast { t.unsolvableDeals += 1 }
        if fast != slow { t.referenceDisagreements += 1 }
        if game.isOver { t.gameOverOnFreshTray += 1 }
    }

    private struct Move { let slot: Int; let origin: Cell }

    private func legalMoves(_ game: Game) -> [Move] {
        var result: [Move] = []
        for slot in 0..<Game.traySize {
            guard let s = game.shape(inSlot: slot) else { continue }
            for p in s.positions where p.mask & game.board.mask == 0 {
                result.append(Move(slot: slot, origin: p.origin))
            }
        }
        return result
    }

    private func bestGreedyMove(_ game: Game, _ options: [Move], rng: inout SeededRNG) -> Move {
        var best: [Move] = []
        var bestScore = Int.min
        for move in options {
            let s = game.shape(inSlot: move.slot)!
            let after = Bitboard.resolve(game.board.mask | s.mask(at: move.origin)!)
            let cleared = game.board.mask.nonzeroBitCount + s.cellCount - after.nonzeroBitCount
            let value = cleared * 10 - isolatedHoles(after) * 6 - roughness(after)
            if value > bestScore { bestScore = value; best = [move] }
            else if value == bestScore { best.append(move) }
        }
        return best[rng.int(below: best.count)]
    }

    /// Empty cells with no empty neighbour: only a single block can ever use them.
    private func isolatedHoles(_ m: UInt64) -> Int {
        var n = 0
        for i in 0..<64 where m & Bitboard.bit(i) == 0 {
            let c = Cell(index: i)
            let ns = [Cell(row: c.row - 1, col: c.col), Cell(row: c.row + 1, col: c.col),
                      Cell(row: c.row, col: c.col - 1), Cell(row: c.row, col: c.col + 1)]
            if !ns.contains(where: { $0.isOnBoard && m & Bitboard.bit($0.index) == 0 }) { n += 1 }
        }
        return n
    }

    /// Number of filled/empty transitions along rows and columns (lower = tidier board).
    private func roughness(_ m: UInt64) -> Int {
        var n = 0
        for r in 0..<8 { for c in 0..<7 {
            if (m >> UInt64(r * 8 + c)) & 1 != (m >> UInt64(r * 8 + c + 1)) & 1 { n += 1 }
        } }
        for r in 0..<7 { for c in 0..<8 {
            if (m >> UInt64(r * 8 + c)) & 1 != (m >> UInt64((r + 1) * 8 + c)) & 1 { n += 1 }
        } }
        return n
    }

    private func printReport(_ totals: [Bot: SimTotals], plan: [(Bot, Int)], seconds: Double) {
        var lines = ["", "===== SIMULATION REPORT =====",
                     String(format: "Wall time: %.1f s (Debug build, includes reference-solver checks)", seconds)]
        for (bot, _) in plan {
            guard let t = totals[bot] else { continue }
            let sorted = t.scores.sorted()
            let nanos = t.dealNanos.sorted()
            func pct(_ p: Double) -> Double {
                nanos.isEmpty ? 0 : Double(nanos[min(nanos.count - 1, Int(Double(nanos.count) * p))]) / 1_000_000
            }
            let mean = nanos.isEmpty ? 0 : Double(nanos.reduce(0, +)) / Double(nanos.count) / 1_000_000
            lines += [
                "-- \(bot.rawValue) bot --",
                "games: \(t.games)   moves: \(t.moves)   trays dealt: \(t.deals)",
                "fallback trays (smaller pieces): \(t.fallbackDeals) (\(String(format: "%.2f", 100 * Double(t.fallbackDeals) / Double(max(t.deals, 1))))%)",
                "IMPOSSIBLE trays: \(t.unsolvableDeals)   unplaceable: \(t.unplaceableDeals)   solver/reference disagreements: \(t.referenceDisagreements)   game over on fresh tray: \(t.gameOverOnFreshTray)",
                "score  median: \(sorted.isEmpty ? 0 : sorted[sorted.count / 2])   max: \(sorted.last ?? 0)",
                String(format: "move+deal time (ms)  mean: %.3f   p50: %.3f   p99: %.3f   max: %.3f", mean, pct(0.5), pct(0.99), pct(1.0)),
            ]
        }
        lines.append("=============================")
        let report = lines.joined(separator: "\n")
        print(report)
        // xcodebuild does not show the test host's stdout, so optionally write the report
        // to a file: run with TEST_RUNNER_SIM_REPORT_PATH=/some/path.txt
        if let path = ProcessInfo.processInfo.environment["SIM_REPORT_PATH"] {
            try? report.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}
