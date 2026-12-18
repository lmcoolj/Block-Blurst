//
//  PersistenceTests.swift
//  Block BlurstTests
//

import Foundation
import Testing
@testable import Block_Blurst

struct SaveStoreTests {
    private func tempStore() -> SaveStore {
        SaveStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("BlockBlurstTests-\(UUID().uuidString)", isDirectory: true))
    }

    private func play(_ game: inout Game, moves: Int) {
        for _ in 0..<moves where !game.isOver {
            for slot in 0..<Game.traySize {
                guard let s = game.shape(inSlot: slot),
                      let p = s.positions.first(where: { $0.mask & game.board.mask == 0 }) else { continue }
                game.place(slot: slot, at: p.origin)
                break
            }
        }
    }

    @Test func noSaveLoadsNil() {
        #expect(tempStore().load() == nil)
    }

    @Test func roundTripResumesExactGame() throws {
        let store = tempStore()
        defer { store.clear() }
        var game = Game(seed: 4242, startMode: .partlyFilled)
        play(&game, moves: 5)   // mid-tray: some slots empty

        try store.save(SavedGame(game: game, bestBeforeGame: 321))
        let loaded = try #require(store.load())

        #expect(loaded.bestBeforeGame == 321)
        #expect(loaded.game.board == game.board)
        #expect(loaded.game.tray == game.tray)
        #expect(loaded.game.score == game.score)
        #expect(loaded.game.rng == game.rng)
        #expect(loaded.game.startMode == .partlyFilled)
        #expect(loaded.game.isOver == game.isOver)

        // The future is identical too.
        var a = game, b = loaded.game
        play(&a, moves: 20)
        play(&b, moves: 20)
        #expect(a.board == b.board)
        #expect(a.tray == b.tray)
        #expect(a.score == b.score)
    }

    @Test func finishedGameIsSavedAsOver() throws {
        let store = tempStore()
        defer { store.clear() }
        let over = Game(board: checkerboard, tray: [nil, shape("square2"), nil])
        try store.save(SavedGame(game: over, bestBeforeGame: 0))
        #expect(try #require(store.load()).game.isOver)
    }

    @Test func corruptFileIsDiscarded() throws {
        let store = tempStore()
        try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)
        #expect(store.load() == nil)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test func unknownVersionIsDiscarded() throws {
        let store = tempStore()
        var saved = SavedGame(game: Game(seed: 1), bestBeforeGame: 0)
        saved.version = 99
        try store.save(saved)
        #expect(store.load() == nil)
    }
}

@MainActor
struct AppSettingsTests {
    private func freshDefaults() -> UserDefaults {
        let name = "BlockBlurstTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func defaultsAreEmptyBoardHapticsOnNoBest() {
        let s = AppSettings(defaults: freshDefaults())
        #expect(s.startMode == .empty)
        #expect(s.hapticsEnabled)
        #expect(s.soundEnabled)
        #expect(s.bestScore == 0)
        #expect(s.dragSensitivity == AppSettings.defaultDragSensitivity)
        #expect(s.dragMultiplier == 1.25)
    }

    @Test func dragSensitivityPersistsAndStaysInRange() {
        let d = freshDefaults()
        let s = AppSettings(defaults: d)
        s.dragSensitivity = 2
        #expect(s.dragMultiplier == 1.5)
        #expect(AppSettings(defaults: d).dragSensitivity == 2)

        s.dragSensitivity = 99
        #expect(s.dragSensitivity == AppSettings.maxDragSensitivity)
        #expect(s.dragMultiplier == 2)
        s.dragSensitivity = -3
        #expect(s.dragSensitivity == 0)

        d.set(42, forKey: "dragSensitivity")   // a bad stored value is clamped on load
        #expect(AppSettings(defaults: d).dragSensitivity == AppSettings.maxDragSensitivity)
    }

    @Test func settingsPersist() {
        let d = freshDefaults()
        let s = AppSettings(defaults: d)
        s.startMode = .partlyFilled
        s.hapticsEnabled = false
        s.soundEnabled = false
        s.record(score: 500)
        s.record(score: 200)   // lower scores never replace the best

        let reloaded = AppSettings(defaults: d)
        #expect(reloaded.startMode == .partlyFilled)
        #expect(!reloaded.hapticsEnabled)
        #expect(!reloaded.soundEnabled)
        #expect(!SoundEffects.isEnabled)
        #expect(reloaded.bestScore == 500)
        #expect(!Haptics.isEnabled)

        reloaded.resetBestScore()
        reloaded.hapticsEnabled = true
        reloaded.soundEnabled = true
        #expect(AppSettings(defaults: d).bestScore == 0)
        #expect(Haptics.isEnabled)
    }
}
