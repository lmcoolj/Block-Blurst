//
//  ArcadeTests.swift
//  Block BlurstTests
//
//  Rules of Block Drop and Sand Blurst, their saves, and the music.
//

import Foundation
import Testing
@testable import Block_Blurst

struct DropGameTests {
    /// Moves `game`'s piece as far as it goes one way.
    private func push(_ game: inout DropGame, _ direction: Int) { while game.move(direction) {} }

    @Test func fourRowsClearTogether() throws {
        var game = DropGame(seed: 1, floorRows: Array(repeating: "#########.", count: 4), first: .bar)
        let turned = game.turn()
        #expect(turned)
        push(&game, 1)
        let before = game.score
        let landed = game.hardDrop()
        let landing = try #require(landed)
        #expect(landing.cleared.count == 4)
        #expect(landing.points == 1600)
        #expect(game.score >= before + 1600)
        #expect(game.lines == 4)
        #expect((0..<DropGame.rows).allSatisfy { r in (0..<DropGame.columns).allSatisfy { game.color(row: r, col: $0) == nil } })
    }

    @Test func rowsAboveAClearMoveDown() throws {
        // The bar fills the bottom row's gap; the odd square above drops by one.
        var game = DropGame(seed: 1, floorRows: ["#.........", "######...."], first: .bar)
        push(&game, 1)
        let landed = game.hardDrop()
        #expect(try #require(landed).cleared.count == 1)
        #expect(game.color(row: DropGame.rows - 1, col: 0) != nil)
        #expect(game.color(row: DropGame.rows - 2, col: 0) == nil)
    }

    @Test func everyBagHasAllSevenShapes() {
        var game = DropGame(seed: 99)
        var seen: [FallingShape] = []
        for _ in 0..<7 {
            seen.append(game.current.shape)
            _ = game.hardDrop()
            if game.isOver { break }
        }
        #expect(Set(seen).count == seen.count)
    }

    @Test func holdSwapsOncePerPiece() {
        var game = DropGame(seed: 3)
        let first = game.current.shape
        let held = game.hold()
        let again = game.hold()
        #expect(held && !again)
        #expect(game.held == first)
        _ = game.hardDrop()
        let swapped = game.hold()
        #expect(swapped)
        #expect(game.current.shape == first)
    }

    @Test func turningFourTimesComesBack() {
        for shape in FallingShape.allCases {
            #expect(Set(shape.cells(turns: 4)) == Set(shape.cells(turns: 0)))
            #expect((0..<4).allSatisfy { shape.cells(turns: $0).count == 4 })
        }
    }

    @Test func fallsWithTimeThenLocks() {
        var game = DropGame(seed: 5)
        var landings = 0
        for _ in 0..<(60 * 25) where game.advance(1.0 / 60, fast: false) != nil { landings += 1 }
        #expect(landings >= 1)
        #expect(DropGame.fallInterval(level: 5) < DropGame.fallInterval(level: 1))
        for level in 1...30 {
            #expect(DropGame.pullInterval(level: level) < DropGame.fallInterval(level: level))
            #expect(SandGame.pullSpeed(level: level) > SandGame.fallSpeed(level: level))
        }
    }

    @Test func stackingUpEndsTheGameAndRandomPlayStaysLegal() {
        for seed in 0..<40 as Range<UInt64> {
            var game = DropGame(seed: seed), rng = SeededRNG(seed: seed)
            var moves = 0
            while !game.isOver, moves < 5000 {
                moves += 1
                switch rng.int(below: 6) {
                case 0: game.turn()
                case 1: game.turn(clockwise: false)
                case 2: game.move(-1)
                case 3: game.move(1)
                case 4: game.hold()
                default: _ = game.hardDrop()
                }
                #expect(game.isOver || game.current.cells.allSatisfy {
                    (0..<DropGame.columns).contains($0.col) && (0..<DropGame.rows).contains($0.row) && game.color(row: $0.row, col: $0.col) == nil
                })
            }
            #expect(game.isOver)
        }
    }

    @Test func saveRoundTrip() throws {
        var game = DropGame(seed: 8)
        _ = game.hardDrop()
        let store = ArcadeStore<DropGame>(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), name: "drop")
        #expect(store.load() == nil)
        try store.save(ArcadeSave(game: game, bestBeforeGame: 7))
        var loaded = try #require(store.load())
        #expect(loaded.bestBeforeGame == 7)
        #expect(loaded.game.score == game.score)
        // The same pieces keep coming after a resume.
        for _ in 0..<5 { _ = loaded.game.hardDrop(); _ = game.hardDrop() }
        #expect(loaded.game.upcoming == game.upcoming)
    }
}

struct SandGameTests {
    private func run(_ game: inout SandGame, seconds: Double) -> [SandGame.Event] {
        var events: [SandGame.Event] = []
        for _ in 0..<Int(seconds * 60) { events += game.advance(1.0 / 60, fast: false) }
        return events
    }
    private func count(_ game: SandGame) -> Int { game.grains.filter { $0 != 0 }.count }

    @Test func pieceBecomes256GrainsAndNoneAreLost() {
        var game = SandGame(seed: 2)
        let event = game.hardDrop()
        #expect(event == .landed)
        #expect(count(game) == 4 * SandGame.grainsPerSquare * SandGame.grainsPerSquare)
        _ = run(&game, seconds: 2)
        #expect(count(game) == 256)
    }

    @Test func sandSpreadsIntoAPile() {
        // A two-square tower can't stay upright: some of it must slide past its own columns.
        var game = SandGame(seed: 2, floorRows: ["0.........", "0.........", "0........."], first: .square, color: 1)
        _ = run(&game, seconds: 1)
        let floor = (SandGame.height - 1) * SandGame.width
        #expect(game.grains[floor + SandGame.grainsPerSquare] != 0)
    }

    @Test func wallToWallClearsOnlyThatColor() {
        var game = SandGame(seed: 2, floorRows: ["1111......", "0000000000"], first: .square, color: 2)
        let events = run(&game, seconds: 1.5)
        #expect(events.contains(.cleared))
        #expect(events.contains { if case .connected(let n, let points, _) = $0 { n == 640 && points == 640 } else { false } })
        #expect(game.clears == 1)
        #expect(game.grains.allSatisfy { $0 == 0 || SandGame.color(of: $0) == 1 })
        #expect(count(game) == 256)
    }

    @Test func aGapDoesNotClear() {
        var game = SandGame(seed: 2, floorRows: ["0000..0000"], first: .square, color: 2)
        #expect(run(&game, seconds: 1).isEmpty)
        #expect(game.clears == 0)
    }

    @Test func steeringStopsAtWalls() {
        var game = SandGame(seed: 2)
        game.move(by: 500)
        #expect(game.current.squares.map(\.x).max()! + SandGame.grainsPerSquare == SandGame.width)
        game.move(by: -500)
        #expect(game.current.squares.map(\.x).min()! == 0)
    }

    @Test func randomPlayEndsAndKeepsSandInTheBox() {
        for seed in 0..<3 as Range<UInt64> {
            var game = SandGame(seed: seed), rng = SeededRNG(seed: seed)
            var pieces = 0
            while !game.isOver, pieces < 400 {
                game.move(by: rng.int(below: 81) - 40)
                if rng.int(below: 2) == 0 { game.turn() }
                _ = game.hardDrop()
                pieces += 1
                _ = run(&game, seconds: 0.3)
            }
            #expect(game.isOver)
            #expect(pieces > 10)
        }
    }

    @Test func saveRoundTrip() throws {
        var game = SandGame(seed: 4)
        _ = game.hardDrop()
        _ = run(&game, seconds: 0.5)
        let loaded = try JSONDecoder().decode(SandGame.self, from: JSONEncoder().encode(game))
        #expect(loaded.grains == game.grains && loaded.current == game.current && loaded.next == game.next)
    }

    @Test func aFrameIsFast() {
        var game = SandGame(seed: 2, floorRows: Array(repeating: "0123012301", count: 14), first: .square, color: 2)
        let clock = ContinuousClock()
        let time = clock.measure { _ = run(&game, seconds: 1) }
        #expect(time < .seconds(1), "one second of sand took \(time)")
    }
}

struct TuneTests {
    @Test func tuneIsCleanAndLoops() throws {
        let samples = Tune.render()
        #expect(samples.count == Int(Tune.duration * Tune.sampleRate))
        #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 0.91 })
        // No click where the loop joins.
        #expect(abs(samples.last! - samples.first!) < 0.3)
        if let dir = ProcessInfo.processInfo.environment["SOUND_EXPORT_DIR"] {
            try SoundTests.wav(samples, sampleRate: Tune.sampleRate).write(to: URL(fileURLWithPath: dir).appendingPathComponent("block-drop-music.wav"))
        }
    }

    @Test func arcadeSoundsAreClean() {
        for sound in ArcadeSound.allCases {
            let samples = Synth.arcade(sound)
            #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
            #expect((samples.map(abs).max() ?? 0) > 0.1)
        }
    }
}
