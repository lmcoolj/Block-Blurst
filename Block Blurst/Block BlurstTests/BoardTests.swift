//
//  BoardTests.swift
//  Block BlurstTests
//
//  Placement validity, line detection and clearing.
//

import Foundation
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
        #expect(Scoring.clearPoints(lines: 2) == 400)
        #expect(Scoring.clearPoints(lines: 3) == 900)
        #expect(Scoring.clearPoints(lines: 4) == 1_600)
        #expect(Scoring.clearPoints(lines: 6) == 3_600)
        // Each extra line in a combo is worth more than the previous one.
        for n in 2...6 {
            #expect(Scoring.clearPoints(lines: n) - Scoring.clearPoints(lines: n - 1)
                    > Scoring.clearPoints(lines: n - 1) - Scoring.clearPoints(lines: max(0, n - 2)))
        }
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

struct ComboTests {
    @Test func biggestPossibleComboIsSixLines() {
        #expect(PieceCatalog.maxLinesInOneMove == 6)
    }

    /// Rows 0–2 and columns 0–2 full except their shared 3×3 corner; one extra block far away
    /// so the board isn't emptied. The 3×3 square in the corner completes 6 lines.
    private func blurstBoard() -> Board {
        var rows: [String] = []
        for r in 0..<8 {
            var line = ""
            for c in 0..<8 {
                let inCorner = r < 3 && c < 3
                let inBand = r < 3 || c < 3
                line += (inBand && !inCorner) || (r == 6 && c == 6) ? "#" : "."
            }
            rows.append(line)
        }
        return Board(rows)
    }

    @Test func sixLineComboIsABlockBlurst() throws {
        var game = Game(board: blurstBoard(), tray: [shape("square3"), shape("dot"), shape("dot")])
        let move = game.place(slot: 0, at: Cell(row: 0, col: 0))
        let result = try #require(move)
        #expect(result.change.linesCleared == 6)
        #expect(result.isBlurst)
        #expect(!result.clearedBoard)
        #expect(result.points == 90 + 3_600 + Scoring.blurstBonus)
        #expect(game.board.filledCount == 1)
    }

    @Test func smallerCombosAreNotABlurst() throws {
        var game = Game(board: Board(["#######.", "#######.", "........", "........",
                                      "........", "........", "........", "........"]),
                        tray: [shape("line2-v"), shape("dot"), shape("dot")])
        let move = game.place(slot: 0, at: Cell(row: 0, col: 7))
        let result = try #require(move)
        #expect(result.change.linesCleared == 2)
        #expect(!result.isBlurst)
        #expect(result.points == 20 + 400 + Scoring.boardClearBonus)
    }

    @Test func cleanBoardsAreCountedAndOldSavesStillLoad() throws {
        var game = Game(board: Board(["#######.", "........", "........", "........",
                                      "........", "........", "........", "........"]),
                        tray: [shape("dot"), shape("dot"), shape("dot")])
        let move = game.place(slot: 0, at: Cell(row: 0, col: 7))
        #expect(move?.clearedBoard == true)
        #expect(game.stats.cleanBoards == 1)

        // A save written before cleanBoards existed.
        let old = #"{"piecesPlaced":3,"linesCleared":1,"traysDealt":2,"fallbackTrays":0,"unplaceableTrays":0}"#
        let stats = try JSONDecoder().decode(GameStats.self, from: Data(old.utf8))
        #expect(stats.cleanBoards == 0)
        #expect(stats.piecesPlaced == 3)
    }
}
