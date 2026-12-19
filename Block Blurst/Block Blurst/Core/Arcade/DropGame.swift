//
//  DropGame.swift
//  Block Blurst
//
//  The rules of Block Drop: pieces fall into a 10-wide, 20-tall well. Fill a row to clear
//  it. Clearing rows raises the level, and higher levels fall faster. The game ends when a
//  new piece has no room. No UIKit, and time only moves through `advance`, so it can be
//  tested exactly.
//

import Foundation

nonisolated struct DropGame: Codable, Sendable {
    static let columns = 10
    /// Rows the player sees. Two more sit hidden on top, where pieces appear.
    static let visibleRows = 20
    static let hiddenRows = 2
    static let rows = visibleRows + hiddenRows
    static let previewCount = 3
    static let linesPerLevel = 10

    struct Piece: Codable, Equatable, Sendable {
        var shape: FallingShape
        var turns = 0
        /// Top-left corner of the shape's box.
        var row: Int
        var col: Int

        var cells: [Cell] { shape.cells(turns: turns).map { Cell(row: row + $0.row, col: col + $0.col) } }
    }

    /// What happened when a piece came to rest.
    struct Landing: Sendable {
        var cells: [Cell]
        /// Full rows, top to bottom, with the shape color of each square before it was cleared.
        var cleared: [(row: Int, colors: [Int])]
        var points: Int
        var leveledUp: Bool
    }

    /// 0 = empty, otherwise the shape's raw value + 1. Row by row from the top.
    private(set) var board = [UInt8](repeating: 0, count: rows * columns)
    private(set) var current: Piece
    private(set) var held: FallingShape?
    /// Holding is allowed once per piece.
    private(set) var canHold = true
    private(set) var upcoming: [FallingShape] = []
    private(set) var score = 0
    private(set) var lines = 0
    private(set) var piecesPlaced = 0
    private(set) var isOver = false
    private var rng: SeededRNG

    private var fallClock = 0.0
    private var restClock = 0.0
    private var restResets = 0

    init(seed: UInt64) {
        rng = SeededRNG(seed: seed)
        current = Piece(shape: .bar, row: 0, col: 0)
        spawn(nextShape())
    }

    #if DEBUG
    /// A prepared board for tests and debug launches: rows of "." and "#" resting on the floor.
    init(seed: UInt64, floorRows: [String], first: FallingShape) {
        self.init(seed: seed)
        for (i, line) in floorRows.enumerated() {
            for (c, ch) in line.enumerated() where ch == "#" {
                board[(Self.rows - floorRows.count + i) * Self.columns + c] = UInt8((c / 2 + i) % 7 + 1)
            }
        }
        spawn(first)
    }
    #endif

    var level: Int { 1 + lines / Self.linesPerLevel }

    /// Seconds per row: 0.8 at level 1, about a fifth quicker each level, never below 0.04.
    static func fallInterval(level: Int) -> Double { max(0.04, 0.8 * pow(0.82, Double(level - 1))) }

    /// Seconds per row while pulling down: about 9 rows a second, and always quicker than falling.
    static func pullInterval(level: Int) -> Double { min(0.11, 0.6 * fallInterval(level: level)) }

    /// The shape color at a square, or nil if it's empty.
    func color(row: Int, col: Int) -> Int? {
        let v = board[row * Self.columns + col]
        return v == 0 ? nil : Int(v) - 1
    }

    /// Where the piece would come to rest if dropped now.
    var ghost: Piece {
        var p = current
        while fits(p.moved(1, 0)) { p.row += 1 }
        return p
    }

    // MARK: Player moves

    @discardableResult mutating func move(_ direction: Int) -> Bool {
        attempt(current.moved(0, direction))
    }

    /// Turns the piece, nudging it off walls and neighbors when there's room close by.
    @discardableResult mutating func turn(clockwise: Bool = true) -> Bool {
        guard !isOver else { return false }
        var turned = current
        turned.turns = (current.turns + (clockwise ? 1 : 3)) & 3
        let side = clockwise ? 1 : -1
        for (r, c) in [(0, 0), (0, -side), (0, side), (1, 0), (-1, 0), (-1, -side), (-1, side), (0, -2 * side), (0, 2 * side), (-2, 0)]
        where attempt(turned.moved(r, c)) {
            return true
        }
        return false
    }

    /// Sets the piece aside, swapping with the one already held.
    @discardableResult mutating func hold() -> Bool {
        guard !isOver, canHold else { return false }
        let swap = held
        held = current.shape
        spawn(swap ?? nextShape())
        canHold = false
        return true
    }

    /// Drops the piece straight down and locks it.
    mutating func hardDrop() -> Landing? {
        guard !isOver else { return nil }
        let target = ghost
        score += 2 * (target.row - current.row)
        current = target
        return lock()
    }

    /// Moves time on. Returns the landing if the piece locked.
    mutating func advance(_ dt: Double, fast: Bool) -> Landing? {
        guard !isOver else { return nil }
        let interval = fast ? Self.pullInterval(level: level) : Self.fallInterval(level: level)
        if fits(current.moved(1, 0)) {
            restClock = 0
            fallClock += dt
            while fallClock >= interval, fits(current.moved(1, 0)) {
                fallClock -= interval
                current.row += 1
                if fast { score += 1 }
            }
        } else {
            fallClock = 0
            restClock += dt
            // Half a second to slide or turn a resting piece; shorter while pulling down.
            if restClock >= (fast ? 0.2 : 0.5) { return lock() }
        }
        return nil
    }

    // MARK: Internals

    private func fits(_ piece: Piece) -> Bool {
        piece.cells.allSatisfy { cell in
            cell.col >= 0 && cell.col < Self.columns && cell.row >= 0 && cell.row < Self.rows
                && board[cell.row * Self.columns + cell.col] == 0
        }
    }

    private mutating func attempt(_ piece: Piece) -> Bool {
        guard !isOver, fits(piece) else { return false }
        current = piece
        // Moving buys a little more time on the ground, but not forever.
        if restResets < 15 { restClock = 0; restResets += 1 }
        return true
    }

    private mutating func lock() -> Landing {
        let cells = current.cells
        for cell in cells { board[cell.row * Self.columns + cell.col] = UInt8(current.shape.rawValue + 1) }
        piecesPlaced += 1

        var cleared: [(row: Int, colors: [Int])] = []
        var kept: [UInt8] = []
        for r in 0..<Self.rows {
            let row = board[(r * Self.columns)..<((r + 1) * Self.columns)]
            if row.allSatisfy({ $0 != 0 }) {
                cleared.append((r, row.map { Int($0) - 1 }))
            } else {
                kept.append(contentsOf: row)
            }
        }
        board = [UInt8](repeating: 0, count: cleared.count * Self.columns) + kept

        let levelBefore = level
        // Like the puzzle, big clears pay off: 100 × lines², times the level.
        let points = 100 * cleared.count * cleared.count * levelBefore
        score += points
        lines += cleared.count
        spawn(nextShape())
        canHold = true
        return Landing(cells: cells, cleared: cleared, points: points, leveledUp: level > levelBefore)
    }

    private mutating func spawn(_ shape: FallingShape) {
        let piece = Piece(shape: shape, row: 0, col: (Self.columns - shape.boxSize) / 2)
        current = piece
        fallClock = 0; restClock = 0; restResets = 0
        if !fits(piece) { isOver = true }
    }

    /// Deals from a shuffled bag of all seven, so no shape stays away for long.
    private mutating func nextShape() -> FallingShape {
        while upcoming.count <= Self.previewCount {
            var bag = FallingShape.allCases
            rng.shuffle(&bag)
            upcoming += bag
        }
        return upcoming.removeFirst()
    }
}

private nonisolated extension DropGame.Piece {
    func moved(_ rows: Int, _ cols: Int) -> Self {
        var p = self
        p.row += rows
        p.col += cols
        return p
    }
}
