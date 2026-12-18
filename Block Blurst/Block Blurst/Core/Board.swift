//
//  Board.swift
//  Block Blurst
//
//  The 8×8 board. Occupancy is stored as a 64-bit mask (bit index = row * 8 + col,
//  row 0 is the top row) so that fit checks and line detection are single
//  bitwise operations. Each filled cell also remembers its color for rendering.
//

import Foundation

nonisolated struct Cell: Hashable, Codable, Sendable, CustomStringConvertible {
    let row: Int
    let col: Int

    init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }

    init(index: Int) {
        self.init(row: index / Board.size, col: index % Board.size)
    }

    var index: Int { row * Board.size + col }
    var isOnBoard: Bool { (0..<Board.size).contains(row) && (0..<Board.size).contains(col) }
    var description: String { "(\(row),\(col))" }
}

/// Bit helpers for a 64-bit 8×8 board.
nonisolated enum Bitboard {
    static let full: UInt64 = .max

    @inline(__always) static func bit(_ index: Int) -> UInt64 { 1 << UInt64(index) }
    @inline(__always) static func rowMask(_ row: Int) -> UInt64 { 0xFF << UInt64(row * 8) }
    @inline(__always) static func colMask(_ col: Int) -> UInt64 { 0x0101_0101_0101_0101 << UInt64(col) }

    /// Mask of every cell that belongs to a completely filled row or column.
    @inline(__always) static func fullLinesMask(_ board: UInt64) -> UInt64 {
        var result: UInt64 = 0
        for i in 0..<8 {
            let r = rowMask(i)
            if board & r == r { result |= r }
            let c = colMask(i)
            if board & c == c { result |= c }
        }
        return result
    }

    /// The board after all full rows and columns have been cleared (simultaneously).
    @inline(__always) static func resolve(_ board: UInt64) -> UInt64 {
        board & ~fullLinesMask(board)
    }

    static func fullRows(_ board: UInt64) -> [Int] {
        (0..<8).filter { board & rowMask($0) == rowMask($0) }
    }

    static func fullCols(_ board: UInt64) -> [Int] {
        (0..<8).filter { board & colMask($0) == colMask($0) }
    }
}

nonisolated struct ClearedCell: Hashable, Sendable {
    let cell: Cell
    let colorIndex: Int
}

/// What happened on the board when a piece was placed.
nonisolated struct BoardChange: Sendable {
    let placedCells: [Cell]
    let clearedRows: [Int]
    let clearedCols: [Int]
    /// Every cell removed by line clears (a cell at a row/column crossing appears once).
    let clearedCells: [ClearedCell]

    var linesCleared: Int { clearedRows.count + clearedCols.count }
}

nonisolated struct Board: Hashable, Codable, Sendable {
    static let size = 8
    static let cellCount = size * size

    /// Occupancy: bit `row * 8 + col` is set when that cell is filled.
    private(set) var mask: UInt64 = 0
    /// Color index per cell. Only meaningful where the cell is filled.
    private(set) var colors: [UInt8] = Array(repeating: 0, count: Board.cellCount)

    init() {}

    var filledCount: Int { mask.nonzeroBitCount }
    var isEmpty: Bool { mask == 0 }

    func isFilled(_ cell: Cell) -> Bool {
        mask & Bitboard.bit(cell.index) != 0
    }

    func colorIndex(at cell: Cell) -> Int? {
        isFilled(cell) ? Int(colors[cell.index]) : nil
    }

    func canPlace(_ shape: Shape, at origin: Cell) -> Bool {
        guard let m = shape.mask(at: origin) else { return false }
        return m & mask == 0
    }

    /// Does `shape` fit anywhere on the board right now?
    func fitsAnywhere(_ shape: Shape) -> Bool {
        shape.positions.contains { $0.mask & mask == 0 }
    }

    /// Places `shape` with its top-left bounding-box corner at `origin`, then clears
    /// every row and column that is now full — all at the same moment.
    /// Returns nil (and leaves the board untouched) if the piece does not fit.
    @discardableResult
    mutating func place(_ shape: Shape, at origin: Cell, colorIndex: Int) -> BoardChange? {
        guard let pieceMask = shape.mask(at: origin), pieceMask & mask == 0 else { return nil }

        mask |= pieceMask
        let placed = shape.cells.map { Cell(row: origin.row + $0.row, col: origin.col + $0.col) }
        for cell in placed { colors[cell.index] = UInt8(colorIndex) }

        let rows = Bitboard.fullRows(mask)
        let cols = Bitboard.fullCols(mask)
        let clearMask = Bitboard.fullLinesMask(mask)

        var cleared: [ClearedCell] = []
        if clearMask != 0 {
            for i in 0..<Board.cellCount where clearMask & Bitboard.bit(i) != 0 {
                cleared.append(ClearedCell(cell: Cell(index: i), colorIndex: Int(colors[i])))
            }
            mask &= ~clearMask
        }
        return BoardChange(placedCells: placed, clearedRows: rows, clearedCols: cols, clearedCells: cleared)
    }

    /// Fills a single cell directly (used to build starting boards). Does not clear lines.
    mutating func fill(_ cell: Cell, colorIndex: Int) {
        precondition(cell.isOnBoard)
        mask |= Bitboard.bit(cell.index)
        colors[cell.index] = UInt8(colorIndex)
    }

    // MARK: Codable (validates the saved data)

    private enum CodingKeys: String, CodingKey { case mask, colors }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let mask = try container.decode(UInt64.self, forKey: .mask)
        let colors = try container.decode([UInt8].self, forKey: .colors)
        guard colors.count == Board.cellCount else {
            throw DecodingError.dataCorruptedError(forKey: .colors, in: container,
                                                   debugDescription: "Expected \(Board.cellCount) colors")
        }
        self.mask = mask
        self.colors = colors
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(mask, forKey: .mask)
        try container.encode(colors, forKey: .colors)
    }
}
