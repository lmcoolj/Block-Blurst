//
//  DebugScenario.swift
//  Block Blurst
//
//  DEBUG builds only: start from a preset board to check clears and game over
//  quickly. Launch with `-scenario clear` or `-scenario gameover`;
//  add `-slowmo` to play animations at 1/10 speed.
//

#if DEBUG
import Foundation

enum DebugScenario: String {
    /// A 2×2 square completes two rows and two columns at once.
    case clear
    /// Placing the single block leaves no room for the square: game over.
    case gameover

    /// Only the first game after launch uses the scenario; restarts are normal games.
    static var consumed = false

    static func fromLaunchArguments() -> DebugScenario? {
        guard !consumed else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-scenario"), i + 1 < args.count else { return nil }
        return DebugScenario(rawValue: args[i + 1])
    }

    var game: Game {
        switch self {
        case .clear:
            return Game(board: Self.board([
                "......##", "......##", "......##", "......##",
                "......##", "......##", "######..", "######..",
            ]), tray: [shape("line2-h"), shape("square2"), shape("dot")])
        case .gameover:
            return Game(board: Self.board([
                "#.#.#.#.", ".#.#.#.#", "#.#.#.#.", ".#.#.#.#",
                "#.#.#.#.", ".#.#.#.#", "#.#.#.#.", ".#.#.#.#",
            ]), tray: [shape("dot"), shape("square2"), nil])
        }
    }

    private func shape(_ id: String) -> Shape { PieceCatalog.shape(id: id)! }

    private static func board(_ rows: [String]) -> Board {
        var board = Board()
        for (r, line) in rows.enumerated() {
            for (c, ch) in line.enumerated() where ch == "#" {
                board.fill(Cell(row: r, col: c), colorIndex: (r + c) % PieceCatalog.colorCount)
            }
        }
        return board
    }
}
#endif
