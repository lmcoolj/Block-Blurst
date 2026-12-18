//
//  Game.swift
//  Block Blurst
//
//  The complete state of one game of Classic mode, and the rules that change it.
//  Pure value type: no UIKit, no SpriteKit. Codable so it can be autosaved and
//  resumed exactly (including the random generator's position).
//

import Foundation

nonisolated enum Scoring {
    /// 10 points for every block placed.
    static func placementPoints(cellCount: Int) -> Int { 10 * cellCount }

    /// Lines cleared together (a combo) score 100 × n²: 100, 400, 900, 1,600, 2,500, 3,600.
    /// Each extra line in the same move is worth more than the one before.
    static func clearPoints(lines: Int) -> Int { 100 * lines * lines }

    /// One-off bonus when a move leaves the whole board empty.
    static let boardClearBonus = 1_000

    /// One-off bonus for the biggest combo the pieces allow (`PieceCatalog.maxLinesInOneMove`):
    /// a BLOCK BLURST.
    static let blurstBonus = 5_000
}

nonisolated struct TraySlot: Hashable, Codable, Sendable {
    let shape: Shape

    init(shape: Shape) { self.shape = shape }

    private enum CodingKeys: String, CodingKey { case shapeID }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .shapeID)
        guard let shape = PieceCatalog.shape(id: id) else {
            throw DecodingError.dataCorruptedError(forKey: .shapeID, in: container,
                                                   debugDescription: "Unknown piece \(id)")
        }
        self.shape = shape
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(shape.id, forKey: .shapeID)
    }
}

nonisolated struct GameStats: Codable, Hashable, Sendable {
    var piecesPlaced = 0
    var linesCleared = 0
    var traysDealt = 0
    var fallbackTrays = 0
    var unplaceableTrays = 0
    /// Times this game the whole board was emptied. Picks the block skin.
    var cleanBoards = 0

    init() {}

    // Saves from before `cleanBoards` existed still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        piecesPlaced = try c.decode(Int.self, forKey: .piecesPlaced)
        linesCleared = try c.decode(Int.self, forKey: .linesCleared)
        traysDealt = try c.decode(Int.self, forKey: .traysDealt)
        fallbackTrays = try c.decode(Int.self, forKey: .fallbackTrays)
        unplaceableTrays = try c.decode(Int.self, forKey: .unplaceableTrays)
        cleanBoards = try c.decodeIfPresent(Int.self, forKey: .cleanBoards) ?? 0
    }
}

nonisolated struct MoveResult: Sendable {
    let slot: Int
    let shape: Shape
    let change: BoardChange
    let placementPoints: Int
    let clearPoints: Int
    /// `Scoring.boardClearBonus` if this move emptied the board, else 0.
    let boardClearPoints: Int
    /// `Scoring.blurstBonus` if this move cleared the most lines possible, else 0.
    let blurstPoints: Int
    let dealtNewTray: Bool
    let isGameOver: Bool

    var points: Int { placementPoints + clearPoints + boardClearPoints + blurstPoints }
    var clearedBoard: Bool { boardClearPoints > 0 }
    var isBlurst: Bool { blurstPoints > 0 }
}

nonisolated struct Game: Codable, Sendable {
    static let traySize = TrayGenerator.traySize

    let startMode: StartMode
    private(set) var board: Board
    /// Three slots; a slot is nil once its piece has been placed.
    private(set) var tray: [TraySlot?]
    private(set) var score = 0
    private(set) var rng: SeededRNG
    private(set) var isOver = false
    private(set) var stats = GameStats()
    private(set) var lastDealKind: DealKind = .random

    var seed: UInt64 { rng.seed }

    init(seed: UInt64, startMode: StartMode = .empty) {
        var rng = SeededRNG(seed: seed)
        let board = startMode == .partlyFilled ? StartBoardGenerator.partlyFilled(rng: &rng) : Board()
        self.startMode = startMode
        self.board = board
        self.rng = rng
        self.tray = Array(repeating: nil, count: Game.traySize)
        dealTray()
        isOver = !hasAnyMove
    }

    /// For tests and debugging: a game in an exact state.
    init(board: Board, tray: [Shape?], seed: UInt64 = 0, startMode: StartMode = .empty) {
        precondition(tray.count == Game.traySize)
        self.startMode = startMode
        self.board = board
        self.rng = SeededRNG(seed: seed)
        self.tray = tray.map { $0.map(TraySlot.init) }
        isOver = !hasAnyMove
    }

    func shape(inSlot slot: Int) -> Shape? {
        guard tray.indices.contains(slot) else { return nil }
        return tray[slot]?.shape
    }

    func canPlace(slot: Int, at origin: Cell) -> Bool {
        guard !isOver, let shape = shape(inSlot: slot) else { return false }
        return board.canPlace(shape, at: origin)
    }

    /// True if at least one piece still in the tray fits somewhere.
    var hasAnyMove: Bool {
        tray.contains { slot in
            guard let shape = slot?.shape else { return false }
            return board.fitsAnywhere(shape)
        }
    }

    /// Places the piece in `slot` at `origin`. Returns nil if the move is not legal.
    @discardableResult
    mutating func place(slot: Int, at origin: Cell) -> MoveResult? {
        guard !isOver, let shape = shape(inSlot: slot),
              let change = board.place(shape, at: origin, colorIndex: shape.colorIndex) else { return nil }

        tray[slot] = nil
        let placementPoints = Scoring.placementPoints(cellCount: shape.cellCount)
        let clearPoints = Scoring.clearPoints(lines: change.linesCleared)
        let boardClearPoints = change.linesCleared > 0 && board.isEmpty ? Scoring.boardClearBonus : 0
        let blurstPoints = change.linesCleared >= PieceCatalog.maxLinesInOneMove ? Scoring.blurstBonus : 0
        score += placementPoints + clearPoints + boardClearPoints + blurstPoints
        stats.piecesPlaced += 1
        stats.linesCleared += change.linesCleared
        if boardClearPoints > 0 { stats.cleanBoards += 1 }

        var dealt = false
        if tray.allSatisfy({ $0 == nil }) {
            dealTray()
            dealt = true
        }
        isOver = !hasAnyMove

        return MoveResult(slot: slot, shape: shape, change: change,
                          placementPoints: placementPoints, clearPoints: clearPoints,
                          boardClearPoints: boardClearPoints, blurstPoints: blurstPoints,
                          dealtNewTray: dealt, isGameOver: isOver)
    }

    private mutating func dealTray() {
        let deal = TrayGenerator.deal(for: board.mask, rng: &rng)
        tray = deal.shapes.map { TraySlot(shape: $0) }
        lastDealKind = deal.kind
        stats.traysDealt += 1
        switch deal.kind {
        case .random: break
        case .fallback: stats.fallbackTrays += 1
        case .unplaceable: stats.unplaceableTrays += 1
        }
    }
}
