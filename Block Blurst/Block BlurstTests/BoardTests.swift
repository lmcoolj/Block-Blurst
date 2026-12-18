//
//  BoardTests.swift
//  Block BlurstTests
//
//  Placement validity, line detection and clearing.
//

import Testing
@testable import Block_Blurst

struct PlacementTests {
    @Test func pieceFitsOnEmptyBoard() {
        var board = Board()
        let change = board.place(shape("square2"), at: Cell(row: 0, col: 0), colorIndex: 2)
        #expect(change != nil)
        #expect(board.filledCount == 4)
        #expect(board.isFilled(Cell(row: 1, col: 1)))
        #expect(board.colorIndex(at: Cell(row: 1, col: 1)) == 2)
        #expect(!board.isFilled(Cell(row: 2, col: 2)))
    }

    @Test func cannotPlaceOffTheBoard() {
        let board = Board()
        #expect(!board.canPlace(shape("line5-h"), at: Cell(row: 0, col: 4)))   // would run to col 8
        #expect(board.canPlace(shape("line5-h"), at: Cell(row: 0, col: 3)))
        #expect(!board.canPlace(shape("line5-v"), at: Cell(row: 4, col: 0)))
        #expect(!board.canPlace(shape("dot"), at: Cell(row: -1, col: 0)))
        #expect(!board.canPlace(shape("dot"), at: Cell(row: 0, col: 8)))
    }

    @Test func cannotOverlapFilledCells() {
        var board = Board()
        board.place(shape("dot"), at: Cell(row: 3, col: 3), colorIndex: 0)
        #expect(!board.canPlace(shape("square2"), at: Cell(row: 2, col: 2)))
        #expect(!board.canPlace(shape("square2"), at: Cell(row: 3, col: 3)))
        #expect(board.canPlace(shape("square2"), at: Cell(row: 4, col: 4)))
        // Failed placement leaves the board untouched.
        let before = board
        #expect(board.place(shape("square2"), at: Cell(row: 2, col: 2), colorIndex: 0) == nil)
        #expect(board == before)
    }

    @Test func shapesWithGapsOnlyNeedTheirOwnCells() {
        // A hook's empty bounding-box corner may sit on a filled cell.
        var board = Board()
        board.fill(Cell(row: 0, col: 1), colorIndex: 0)
        // hook-a = "#." / "#." / "##" -> (0,1) is a gap
        #expect(board.canPlace(shape("hook-a"), at: Cell(row: 0, col: 0)))
    }

    @Test func everyCatalogShapeHasValidGeometry() {
        for s in PieceCatalog.all {
            #expect(s.baseMask.nonzeroBitCount == s.cellCount, "\(s.id)")
            #expect(s.positions.count == (9 - s.width) * (9 - s.height), "\(s.id)")
            #expect(s.weight > 0)
            #expect((0..<PieceCatalog.colorCount).contains(s.colorIndex))
        }
        // No two catalog entries are the same shape.
        #expect(Set(PieceCatalog.all.map(\.baseMask)).count == PieceCatalog.all.count)
        #expect(PieceCatalog.totalWeight == 55)
    }
}

struct LineClearTests {
    @Test func noClearWhenLineIncomplete() {
        var board = Board()
        let change = board.place(shape("line5-h"), at: Cell(row: 2, col: 0), colorIndex: 1)!
        #expect(change.linesCleared == 0)
        #expect(change.clearedCells.isEmpty)
        #expect(board.filledCount == 5)
    }

    @Test func completingARowClearsIt() {
        var board = Board([
            "........",
            "........",
            "........",
            "........",
            "........",
            "#####...",
            "........",
            "........",
        ])
        let change = board.place(shape("line3-h"), at: Cell(row: 5, col: 5), colorIndex: 1)!
        #expect(change.clearedRows == [5])
        #expect(change.clearedCols.isEmpty)
        #expect(change.clearedCells.count == 8)
        #expect(board.isEmpty)
    }

    @Test func completingAColumnClearsIt() {
        var board = Board([
            "...#....",
            "...#....",
            "...#....",
            "...#....",
            "...#....",
            "........",
            "........",
            "........",
        ])
        board.fill(Cell(row: 0, col: 0), colorIndex: 0)   // an unrelated block survives
        let change = board.place(shape("line3-v"), at: Cell(row: 5, col: 3), colorIndex: 1)!
        #expect(change.clearedCols == [3])
        #expect(change.clearedRows.isEmpty)
        #expect(board.filledCount == 1)
        #expect(board.isFilled(Cell(row: 0, col: 0)))
    }

    @Test func simultaneousRowAndColumnClear() {
        // Row 3 and column 4 both miss only (3,4).
        var board = Board([
            "....#...",
            "....#...",
            "....#...",
            "####.###",
            "....#...",
            "....#...",
            "....#...",
            "#...#...",
        ])
        let change = board.place(shape("dot"), at: Cell(row: 3, col: 4), colorIndex: 0)!
        #expect(change.clearedRows == [3])
        #expect(change.clearedCols == [4])
        #expect(change.clearedCells.count == 15)          // 8 + 8 − shared corner
        #expect(board.filledCount == 1)                   // only (7,0) is left
        #expect(board.isFilled(Cell(row: 7, col: 0)))
    }

    @Test func multipleRowsAndColumnsClearTogether() {
        // A 2×2 square completes rows 6–7 and columns 6–7 at once.
        var board = Board([
            "......##",
            "......##",
            "......##",
            "......##",
            "......##",
            "......##",
            "######..",
            "######..",
        ])
        let change = board.place(shape("square2"), at: Cell(row: 6, col: 6), colorIndex: 2)!
        #expect(change.clearedRows == [6, 7])
        #expect(change.clearedCols == [6, 7])
        #expect(change.linesCleared == 4)
        #expect(change.clearedCells.count == 28)          // 16 + 16 − 4 shared
        #expect(board.isEmpty)
    }

    @Test func clearedCellsRememberTheirColors() {
        var board = Board()
        board.fill(Cell(row: 0, col: 0), colorIndex: 4)
        for c in 1..<7 { board.fill(Cell(row: 0, col: c), colorIndex: 1) }
        let change = board.place(shape("dot"), at: Cell(row: 0, col: 7), colorIndex: 3)!
        let colors = Dictionary(uniqueKeysWithValues: change.clearedCells.map { ($0.cell, $0.colorIndex) })
        #expect(colors[Cell(row: 0, col: 0)] == 4)
        #expect(colors[Cell(row: 0, col: 3)] == 1)
        #expect(colors[Cell(row: 0, col: 7)] == 3)
    }

    @Test func bitboardResolveMatchesBoardPlace() {
        var rng = SeededRNG(seed: 99)
        for _ in 0..<2_000 {
            let mask = rng.next() | rng.next()           // ~75% dense, often has full lines
            let rows = Bitboard.fullRows(mask), cols = Bitboard.fullCols(mask)
            var expected = mask
            for r in rows { for c in 0..<8 { expected &= ~Bitboard.bit(r * 8 + c) } }
            for c in cols { for r in 0..<8 { expected &= ~Bitboard.bit(r * 8 + c) } }
            #expect(Bitboard.resolve(mask) == expected)
        }
    }
}

struct ScoringTests {
    @Test func clearPointsRewardMultiLineClears() {
        #expect(Scoring.clearPoints(lines: 0) == 0)
        #expect(Scoring.clearPoints(lines: 1) == 100)
        #expect(Scoring.clearPoints(lines: 2) == 300)
        #expect(Scoring.clearPoints(lines: 3) == 600)
        #expect(Scoring.clearPoints(lines: 4) == 1_000)
    }

    @Test func gameScoresPlacementAndClears() {
        let board = Board([
            "#.......",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "######..",
        ])
        var game = Game(board: board, tray: [shape("line2-h"), shape("dot"), shape("dot")])
        let result = game.place(slot: 0, at: Cell(row: 7, col: 6))!
        #expect(result.placementPoints == 20)
        #expect(result.clearPoints == 100)
        #expect(result.boardClearPoints == 0)          // (0,0) is still filled
        #expect(game.score == 120)
    }

    @Test func emptyingTheBoardEarnsBonus() {
        let board = Board([
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "######..",
        ])
        var game = Game(board: board, tray: [shape("line2-h"), shape("dot"), shape("dot")])
        let result = game.place(slot: 0, at: Cell(row: 7, col: 6))!
        #expect(result.clearedBoard)
        #expect(result.points == 20 + 100 + Scoring.boardClearBonus)
        #expect(game.score == 1_120)
    }

    @Test func placingOnEmptyBoardIsNotABoardClear() {
        var game = Game(board: Board(), tray: [shape("dot"), shape("dot"), shape("dot")])
        #expect(game.place(slot: 0, at: Cell(row: 0, col: 0))!.boardClearPoints == 0)
    }
}
