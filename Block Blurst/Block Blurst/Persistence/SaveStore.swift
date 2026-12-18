//
//  SaveStore.swift
//  Block Blurst
//
//  Saves the game in progress as a small JSON file in Application Support, so
//  the app resumes exactly where the player left off (board, tray, score and
//  the random generator's position). Nothing leaves the device.
//

import Foundation

/// What is written to disk. Versioned so a future format change can migrate or
/// safely discard old saves.
nonisolated struct SavedGame: Codable, Sendable {
    static let currentVersion = 1

    var version = SavedGame.currentVersion
    var game: Game
    /// The best score as it stood when this game began, so "New best score"
    /// is still judged correctly after a resume.
    var bestBeforeGame: Int
}

nonisolated struct SaveStore: Sendable {
    let fileURL: URL

    init(directory: URL) {
        fileURL = directory.appendingPathComponent("current-game.json")
    }

    /// The app's own Application Support folder.
    static var standard: SaveStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SaveStore(directory: base.appendingPathComponent("BlockBlurst", isDirectory: true))
    }

    func encode(_ saved: SavedGame) throws -> Data {
        try JSONEncoder().encode(saved)
    }

    func write(_ data: Data) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func save(_ saved: SavedGame) throws {
        try write(encode(saved))
    }

    /// The saved game, or nil if there is none. A file that is unreadable or from
    /// an unknown future version is removed so the app simply starts fresh.
    func load() -> SavedGame? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        guard let saved = try? JSONDecoder().decode(SavedGame.self, from: data),
              saved.version == SavedGame.currentVersion else {
            clear()
            return nil
        }
        return saved
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
