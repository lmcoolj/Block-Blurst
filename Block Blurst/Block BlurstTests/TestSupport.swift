//
//  TestSupport.swift
//  Block BlurstTests
//

@testable import Block_Blurst

extension Board {
    /// Builds a board from 8 strings of `#` (filled) and `.` (empty), top row first.
    init(_ rows: [String]) {
        precondition(rows.count == Board.size)
        self.init()
        for (r, line) in rows.enumerated() {
            precondition(line.count == Board.size, "Row \(r) must have 8 characters")
            for (c, ch) in line.enumerated() where ch == "#" {
                fill(Cell(row: r, col: c), colorIndex: 0)
            }
        }
    }
}

func shape(_ id: String) -> Shape {
    guard let s = PieceCatalog.shape(id: id) else { fatalError("No shape \(id)") }
    return s
}

/// A deliberately simple reference solver, written independently of `TraySolver`:
/// it walks every row/column origin with `Board.place` (array-based, no bitboard
/// search or memo) and tries pieces in every order.
func referenceSolvable(_ board: Board, _ shapes: [Shape]) -> Bool {
    if shapes.isEmpty { return true }
    for i in shapes.indices {
        for row in 0..<Board.size {
            for col in 0..<Board.size {
                var next = board
                guard next.place(shapes[i], at: Cell(row: row, col: col), colorIndex: 0) != nil else { continue }
                var rest = shapes
                rest.remove(at: i)
                if referenceSolvable(next, rest) { return true }
            }
        }
    }
    return false
}
