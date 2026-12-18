//
//  Shape.swift
//  Block Blurst
//
//  A fixed-orientation polyomino. Pieces never rotate: each orientation that
//  can be dealt is its own entry in the catalog.
//

import Foundation

nonisolated struct Shape: Hashable, Sendable, CustomStringConvertible {
    /// One way this shape can sit on the board.
    struct Position: Hashable, Sendable {
        let origin: Cell
        let mask: UInt64
    }

    let id: String
    /// Cell offsets from the top-left of the shape's bounding box.
    let cells: [Cell]
    let width: Int
    let height: Int
    /// Relative chance of being drawn. See `PieceCatalog`.
    let weight: Int
    /// Index into the active color palette.
    let colorIndex: Int
    /// Occupancy mask with the bounding box at the top-left corner of the board.
    let baseMask: UInt64
    /// Every position where this shape lies fully on the board.
    let positions: [Position]

    /// - Parameter pattern: rows of `#` (block) and `.` (gap), top to bottom.
    init(id: String, pattern: [String], weight: Int, colorIndex: Int) {
        var raw: [Cell] = []
        for (r, line) in pattern.enumerated() {
            for (c, ch) in line.enumerated() where ch == "#" {
                raw.append(Cell(row: r, col: c))
            }
        }
        precondition(!raw.isEmpty, "Shape \(id) has no cells")
        let minRow = raw.map(\.row).min()!
        let minCol = raw.map(\.col).min()!
        let cells = raw.map { Cell(row: $0.row - minRow, col: $0.col - minCol) }
        let height = cells.map(\.row).max()! + 1
        let width = cells.map(\.col).max()! + 1
        precondition(width <= Board.size && height <= Board.size)

        let baseMask = cells.reduce(UInt64(0)) { $0 | Bitboard.bit($1.index) }
        var positions: [Position] = []
        for row in 0...(Board.size - height) {
            for col in 0...(Board.size - width) {
                let origin = Cell(row: row, col: col)
                positions.append(Position(origin: origin, mask: baseMask << UInt64(origin.index)))
            }
        }

        self.id = id
        self.cells = cells
        self.width = width
        self.height = height
        self.weight = weight
        self.colorIndex = colorIndex
        self.baseMask = baseMask
        self.positions = positions
    }

    var cellCount: Int { cells.count }

    /// The board mask for this shape with its bounding box's top-left at `origin`,
    /// or nil if any part would fall off the board.
    func mask(at origin: Cell) -> UInt64? {
        guard origin.row >= 0, origin.col >= 0,
              origin.row + height <= Board.size,
              origin.col + width <= Board.size else { return nil }
        return baseMask << UInt64(origin.index)
    }

    var description: String { id }

    // Shapes are identified by id alone.
    static func == (lhs: Shape, rhs: Shape) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
