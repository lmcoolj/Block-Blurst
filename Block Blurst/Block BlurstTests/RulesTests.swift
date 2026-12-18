//
//  RulesTests.swift
//  Block BlurstTests
//
//  Game over, tray flow, solver, generator, RNG and saving.
//

import Foundation
import Testing
@testable import Block_Blurst

/// Every other cell filled, offset per row: no two empty cells touch, no line is full.
let checkerboard = Board([
    "#.#.#.#.",
    ".#.#.#.#",
    "#.#.#.#.",
    ".#.#.#.#",
    "#.#.#.#.",
    ".#.#.#.#",
    "#.#.#.#.",
    ".#.#.#.#",
])

struct GameOverTests {
    @Test func gameOverWhenNothingFits() {
        let game = Game(board: checkerboard, tray: [shape("line2-h"), shape("square2"), shape("line3-v")])
        #expect(game.isOver)
        #expect(!game.hasAnyMove)
    }

    @Test func notOverWhileAnyPieceFits() {
        let game = Game(board: checkerboard, tray: [shape("line2-h"), shape("dot"), shape("square3")])
        #expect(!game.isOver)
    }

    @Test func placedSlotsDoNotCountAsMoves() {
        // Only a dot fits, and that slot is empty.
        let game = Game(board: checkerboard, tray: [nil, shape("square2"), shape("line2-v")])
        #expect(game.isOver)
    }

    @Test func gameOverAfterPlayersOwnMove() {
        // After the dot is used, the remaining square cannot fit.
        var game = Game(board: checkerboard, tray: [shape("dot"), shape("square2"), nil])
        #expect(!game.isOver)
        let result = game.place(slot: 0, at: Cell(row: 0, col: 1))!
        #expect(result.isGameOver)
        #expect(game.isOver)
        #expect(game.place(slot: 1, at: Cell(row: 0, col: 0)) == nil)   // no moves after game over
    }

    @Test func illegalMovesAreRejected() {
        var game = Game(seed: 1)
        let s = game.shape(inSlot: 0)!
        #expect(game.place(slot: 0, at: Cell(row: 8, col: 0)) == nil)
        #expect(game.place(slot: 5, at: Cell(row: 0, col: 0)) == nil)
        #expect(game.place(slot: 0, at: Cell(row: 0, col: 0)) != nil)
        #expect(game.shape(inSlot: 0) == nil)
        #expect(game.place(slot: 0, at: Cell(row: 4, col: 4)) == nil)   // slot already used
        #expect(game.board.filledCount == s.cellCount)
    }
}

struct TrayFlowTests {
    @Test func newTrayOnlyAfterAllThreePlaced() {
        var game = Game(seed: 42)
        #expect(game.tray.allSatisfy { $0 != nil })
        var dealtAt: [Int] = []
        for move in 0..<3 {
            // Place the lowest remaining slot wherever it first fits.
            let slot = game.tray.firstIndex { $0 != nil }!
            let pos = game.shape(inSlot: slot)!.positions.first { $0.mask & game.board.mask == 0 }!
            let result = game.place(slot: slot, at: pos.origin)!
            if result.dealtNewTray { dealtAt.append(move) }
        }
        #expect(dealtAt == [2])
        #expect(game.tray.allSatisfy { $0 != nil })
        #expect(game.stats.traysDealt == 2)
    }

    @Test func emptyStartIsEmpty() {
        let game = Game(seed: 7, startMode: .empty)
        #expect(game.board.isEmpty)
        #expect(game.score == 0)
        #expect(!game.isOver)
    }
}

struct SolverTests {
    /// Rows 0–5 alternate so nothing wider than 1 fits there; row 6 is offset so
    /// no column is ever complete; row 7 is empty.
    let stripes = Board([
        "#.#.#.#.",
        "#.#.#.#.",
        "#.#.#.#.",
        "#.#.#.#.",
        "#.#.#.#.",
        "#.#.#.#.",
        ".#.#.#.#",
        "........",
    ])

    @Test func needsLineClearBetweenPlacements() {
        // Two 4-lines fill row 7, it clears, and only then does the third fit.
        let pieces = [shape("line4-h"), shape("line4-h"), shape("line4-h")]
        #expect(TraySolver.isSolvable(board: stripes.mask, shapes: pieces))
        #expect(referenceSolvable(stripes, pieces))
        // Without the clear, a third 4-line would have nowhere to go.
        let rowSevenFilled = stripes.mask | Bitboard.rowMask(7)
        #expect(!shape("line4-h").positions.contains { $0.mask & rowSevenFilled == 0 })
    }

    @Test func detectsUnsolvableTray() {
        let pieces = [shape("line4-h"), shape("line4-h"), shape("square2")]
        #expect(!TraySolver.isSolvable(board: stripes.mask, shapes: pieces))
        #expect(!referenceSolvable(stripes, pieces))
    }

    @Test func solutionReplaysOnRealBoard() {
        var rng = SeededRNG(seed: 2024)
        var checked = 0
        while checked < 300 {
            var board = Board()
            let density = 20 + rng.int(below: 25)
            for _ in 0..<density { board.fill(Cell(index: rng.int(below: 64)), colorIndex: 0) }
            let mask = Bitboard.resolve(board.mask)
            var clean = Board()
            for i in 0..<64 where mask & Bitboard.bit(i) != 0 { clean.fill(Cell(index: i), colorIndex: 0) }

            let tier = TrayGenerator.tiers[0]
            let pieces = (0..<3).map { _ in TrayGenerator.pick(from: tier, rng: &rng) }
            guard let steps = TraySolver.solve(board: clean.mask, shapes: pieces) else { continue }
            var replay = clean
            for step in steps {
                #expect(replay.place(pieces[step.shapeIndex], at: step.origin, colorIndex: 0) != nil)
            }
            #expect(Set(steps.map(\.shapeIndex)) == [0, 1, 2])
            checked += 1
        }
    }

    @Test func agreesWithReferenceSolverOnRandomBoards() {
        // Dense boards keep the slow reference solver fast and produce plenty of
        // unsolvable trays, so both answers get exercised.
        var rng = SeededRNG(seed: 77)
        var solvable = 0, unsolvable = 0
        for _ in 0..<400 {
            var mask: UInt64 = 0
            let fill = 36 + rng.int(below: 18)
            for _ in 0..<fill { mask |= Bitboard.bit(rng.int(below: 64)) }
            mask = Bitboard.resolve(mask)
            var board = Board()
            for i in 0..<64 where mask & Bitboard.bit(i) != 0 { board.fill(Cell(index: i), colorIndex: 0) }

            let pieces = (0..<3).map { _ in TrayGenerator.pick(from: TrayGenerator.tiers[0], rng: &rng) }
            let fast = TraySolver.isSolvable(board: mask, shapes: pieces)
            let slow = referenceSolvable(board, pieces)
            #expect(fast == slow, "Disagreement on board \(String(mask, radix: 16)) with \(pieces)")
            if fast { solvable += 1 } else { unsolvable += 1 }
        }
        #expect(solvable > 20)
        #expect(unsolvable > 20)
    }
}

struct GeneratorTests {
    @Test func checkerboardFallsBackToSingles() {
        // Only single blocks fit on a checkerboard, so the generator must fall
        // all the way back and deal three of them.
        var rng = SeededRNG(seed: 5)
        let deal = TrayGenerator.deal(for: checkerboard.mask, rng: &rng)
        #expect(deal.kind == .fallback)
        #expect(deal.shapes.map(\.id) == ["dot", "dot", "dot"])
        #expect(TraySolver.isSolvable(board: checkerboard.mask, shapes: deal.shapes))
    }

    @Test func invalidFullBoardIsReportedUnplaceable() {
        var rng = SeededRNG(seed: 5)
        let deal = TrayGenerator.deal(for: Bitboard.full, rng: &rng)
        #expect(deal.kind == .unplaceable)
        #expect(deal.shapes.count == 3)
    }

    @Test func dealsAreAlwaysSolvable() {
        var rng = SeededRNG(seed: 11)
        for _ in 0..<1_000 {
            var mask: UInt64 = 0
            let fill = rng.int(below: 50)
            for _ in 0..<fill { mask |= Bitboard.bit(rng.int(below: 64)) }
            mask = Bitboard.resolve(mask)
            let deal = TrayGenerator.deal(for: mask, rng: &rng)
            #expect(deal.kind != .unplaceable)
            #expect(TraySolver.isSolvable(board: mask, shapes: deal.shapes))
        }
    }

    @Test func drawFrequenciesMatchWeights() {
        var rng = SeededRNG(seed: 3)
        let tier = TrayGenerator.tiers[0]
        let draws = 220_000
        var counts: [String: Int] = [:]
        for _ in 0..<draws { counts[TrayGenerator.pick(from: tier, rng: &rng).id, default: 0] += 1 }
        for s in PieceCatalog.all {
            let expected = Double(draws) * Double(s.weight) / Double(tier.totalWeight)
            let actual = Double(counts[s.id] ?? 0)
            #expect(abs(actual - expected) / expected < 0.08, "\(s.id): \(actual) vs \(expected)")
        }
    }
}

struct StartBoardTests {
    @Test func partlyFilledHasExactDensityAndNoFullLines() {
        for seed in 0..<500 {
            var rng = SeededRNG(seed: UInt64(seed))
            let board = StartBoardGenerator.partlyFilled(rng: &rng)
            #expect(board.filledCount == StartBoardGenerator.partlyFilledCellCount)
            #expect(Bitboard.fullLinesMask(board.mask) == 0)
        }
    }

    @Test func partlyFilledGameStartsWithSolvableTray() {
        for seed in 0..<300 {
            let game = Game(seed: UInt64(seed), startMode: .partlyFilled)
            #expect(game.board.filledCount == StartBoardGenerator.partlyFilledCellCount)
            #expect(!game.isOver)
            let shapes = game.tray.compactMap { $0?.shape }
            #expect(shapes.count == 3)
            #expect(TraySolver.isSolvable(board: game.board.mask, shapes: shapes))
        }
    }
}

struct DeterminismTests {
    @Test func rngIsReproducible() {
        var a = SeededRNG(seed: 123), b = SeededRNG(seed: 123), c = SeededRNG(seed: 124)
        let sa = (0..<50).map { _ in a.next() }
        let sb = (0..<50).map { _ in b.next() }
        let sc = (0..<50).map { _ in c.next() }
        #expect(sa == sb)
        #expect(sa != sc)
    }

    @Test func intBelowStaysInRange() {
        var rng = SeededRNG(seed: 9)
        for n in [1, 2, 3, 7, 55, 64, 1000] {
            for _ in 0..<500 { #expect((0..<n).contains(rng.int(below: n))) }
        }
    }

    @Test func sameSeedSameGame() {
        #expect(playScript(seed: 555) == playScript(seed: 555))
        #expect(playScript(seed: 555) != playScript(seed: 556))
    }

    @Test func savedGameResumesExactly() throws {
        var original = Game(seed: 31_337, startMode: .partlyFilled)
        for _ in 0..<7 { firstFitMove(&original) }

        let data = try JSONEncoder().encode(original)
        var restored = try JSONDecoder().decode(Game.self, from: data)

        #expect(restored.board == original.board)
        #expect(restored.tray == original.tray)
        #expect(restored.score == original.score)
        #expect(restored.rng == original.rng)
        #expect(restored.startMode == .partlyFilled)

        // Both copies must produce the same future, including future trays.
        for _ in 0..<30 {
            guard !original.isOver else { break }
            firstFitMove(&original)
            firstFitMove(&restored)
            #expect(restored.board == original.board)
            #expect(restored.tray == original.tray)
            #expect(restored.score == original.score)
        }
    }

    @Test func corruptSaveIsRejected() {
        let bad = #"{"shapeID":"no-such-piece"}"#.data(using: .utf8)!
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(TraySlot.self, from: bad) }
    }

    private func firstFitMove(_ game: inout Game) {
        for slot in 0..<Game.traySize {
            guard let s = game.shape(inSlot: slot),
                  let pos = s.positions.first(where: { $0.mask & game.board.mask == 0 }) else { continue }
            game.place(slot: slot, at: pos.origin)
            return
        }
    }

    private func playScript(seed: UInt64) -> [String] {
        var game = Game(seed: seed)
        var log: [String] = []
        for _ in 0..<40 where !game.isOver {
            log.append(game.tray.map { $0?.shape.id ?? "-" }.joined(separator: ","))
            firstFitMove(&game)
        }
        return log
    }
}
