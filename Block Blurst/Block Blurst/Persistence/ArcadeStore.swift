//
//  ArcadeStore.swift
//  Block Blurst
//
//  Saves a Block Drop or Sand Blurst game in progress, next to the puzzle's own save file
//  and just as private: a small JSON file that never leaves the device.
//

import Foundation

nonisolated struct ArcadeSave<Game: Codable & Sendable>: Codable, Sendable {
    var version = 1
    var game: Game
    /// The best score when this game began, for "New best score".
    var bestBeforeGame: Int
}

nonisolated struct ArcadeStore<Game: Codable & Sendable>: Sendable {
    let fileURL: URL

    init(directory: URL = SaveStore.standard.fileURL.deletingLastPathComponent(), name: String) {
        fileURL = directory.appendingPathComponent(name + ".json")
    }

    func save(_ saved: ArcadeSave<Game>) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(saved)
            .write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// The saved game, or nil if there's none or it can't be read.
    func load() -> ArcadeSave<Game>? {
        guard let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode(ArcadeSave<Game>.self, from: data),
              saved.version == 1 else { return nil }
        return saved
    }
}
