//
//  StartBoardGenerator.swift
//  Block Blurst
//
//  Builds the "Partly filled" starting board: blocks scattered in small clumps
//  so it looks like a game in progress, never with a complete row or column.
//

import Foundation

nonisolated enum StartMode: String, Codable, CaseIterable, Sendable {
    case empty
    case partlyFilled
}

nonisolated enum StartBoardGenerator {
    /// 16 of 64 cells = 25%.
    static let partlyFilledCellCount = 16

    static func partlyFilled(rng: inout SeededRNG, cellCount: Int = partlyFilledCellCount) -> Board {
        var board = Board()

        func canAdd(_ index: Int) -> Bool {
            let bit = Bitboard.bit(index)
            return board.mask & bit == 0 && Bitboard.fullLinesMask(board.mask | bit) == 0
        }

        while board.filledCount < cellCount {
            let starts = (0..<Board.cellCount).filter(canAdd)
            guard !starts.isEmpty else { break }

            var clump = [starts[rng.int(below: starts.count)]]
            let color = rng.int(below: PieceCatalog.colorCount)
            board.fill(Cell(index: clump[0]), colorIndex: color)

            let clumpSize = 1 + rng.int(below: 4)   // 1...4 cells
            while clump.count < clumpSize && board.filledCount < cellCount {
                let options = Set(clump.flatMap(neighbors)).filter(canAdd).sorted()
                guard !options.isEmpty else { break }
                let next = options[rng.int(below: options.count)]
                board.fill(Cell(index: next), colorIndex: color)
                clump.append(next)
            }
        }
        return board
    }

    private static func neighbors(_ index: Int) -> [Int] {
        let cell = Cell(index: index)
        return [Cell(row: cell.row - 1, col: cell.col), Cell(row: cell.row + 1, col: cell.col),
                Cell(row: cell.row, col: cell.col - 1), Cell(row: cell.row, col: cell.col + 1)]
            .filter(\.isOnBoard)
            .map(\.index)
    }
}
