//
//  DebugScenario.swift
//  Block Blurst
//
//  DEBUG builds only: start from a preset board to check clears and game over
//  quickly. Launch with `-scenario clear`, `-scenario gameover` or
//  `-scenario blurst`; add `-skin watermelon|lava|magma` to start with a block
//  skin, and `-slowmo` to play animations at 1/10 speed. `-game drop` or `-game sand` opens
//  that game without the menu; add `-prepared` for a board that's one move from a big clear.
//

#if DEBUG
import Foundation

enum DebugScenario: String {
    /// A 2×2 square completes two rows and two columns at once.
    case clear
    /// Placing the single block leaves no room for the square: game over.
    case gameover
    /// The 3×3 square completes 3 rows and 3 columns at once (a BLOCK BLURST) and
    /// empties the board, revealing the first block skin.
    case blurst

    /// `-skin <name>`: start with this block skin (for checking the artwork).
    static let skinOverride: BlockSkin? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-skin"), i + 1 < args.count else { return nil }
        return ["classic": .classic, "watermelon": .watermelon, "lava": .lava, "magma": .magma][args[i + 1]]
    }()

    /// `-game drop|sand`: open this game right away, skipping the menu.
    static let launchGame: GameKind? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-game"), i + 1 < args.count else { return nil }
        return GameKind(rawValue: args[i + 1])
    }()

    static let wantsPreparedArcade = ProcessInfo.processInfo.arguments.contains("-prepared")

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
        case .blurst:
            return Game(board: Self.board([
                "...#####", "...#####", "...#####", "###.....",
                "###.....", "###.....", "###.....", "###.....",
            ]), tray: [shape("square3"), shape("dot"), shape("line3-h")])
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
