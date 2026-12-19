//
//  DropScene.swift
//  Block Blurst
//
//  Draws Block Drop and plays its music. The rules live in `DropGame`.
//

import SpriteKit

final class DropScene: ArcadeScene {
    private(set) var game: DropGame
    private var bestBeforeGame: Int
    private let store: ArcadeStore<DropGame>
    private let saveQueue = DispatchQueue(label: "BlockBlurst.save.drop", qos: .utility)

    private var cell: CGFloat = 30
    /// One sprite per visible square, hidden when empty.
    private var squares: [SKSpriteNode] = []
    private var pieceNodes: [SKSpriteNode] = []
    private var ghostNodes: [SKSpriteNode] = []
    /// Time left before play resumes after rows burst.
    private var burstPause = 0.0

    init(size: CGSize, best: Int, store: ArcadeStore<DropGame> = ArcadeStore(name: "drop-game")) {
        self.store = store
        let saved = store.load()
        game = saved?.game ?? DropGame(seed: SeededRNG.randomSeed())
        bestBeforeGame = saved?.bestBeforeGame ?? best
        #if DEBUG
        if DebugScenario.wantsPreparedArcade {
            game = DropGame(seed: 5, floorRows: Array(repeating: "#########.", count: 4), first: .bar)
        }
        #endif
        super.init(size: size)
        bestScore = best
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: ArcadeScene

    override var kind: GameKind { .drop }
    override var fieldAspect: CGFloat { CGFloat(DropGame.columns) / CGFloat(DropGame.visibleRows) }
    override var steerDistance: CGFloat { cell * 0.95 }
    override var score: Int { game.score }
    override var isOver: Bool { game.isOver }
    override var isResumable: Bool { !game.isOver && (game.piecesPlaced > 0 || game.score > 0) }
    override var isNewBest: Bool { game.score > bestBeforeGame }
    override var infoText: String { "LEVEL \(game.level)\n\(game.lines) \(game.lines == 1 ? "ROW" : "ROWS")" }
    override var canHold: Bool { true }

    override func runningChanged() {
        if isRunning {
            Music.shared.setLevel(game.level)
            Music.shared.play()
        } else {
            Music.shared.pause()
            if game.isOver { Music.shared.rewind() }
        }
    }

    override func startNewGame(best: Int) {
        game = DropGame(seed: SeededRNG.randomSeed())
        bestBeforeGame = best
        bestScore = best
        burstPause = 0
        effectLayer.removeAllChildren()
        Music.shared.rewind()
        refresh()
        refreshSides()
        refreshHUD()
        onChanged?()
        waitForTap()
    }

    override func saveNow() {
        let saved = ArcadeSave(game: game, bestBeforeGame: bestBeforeGame), store = store
        saveQueue.async { try? store.save(saved) }
    }

    override func steer(_ steps: Int) {
        var moved = false
        for _ in 0..<abs(steps) where game.move(steps.signum()) { moved = true }
        if moved { haptics.snapped(); refresh() }
    }

    override func turnPiece(clockwise: Bool) {
        guard game.turn(clockwise: clockwise) else { return }
        haptics.snapped()
        SoundEffects.shared.play(.turn)
        refresh()
    }

    override func dropPiece() {
        guard let landing = game.hardDrop() else { return }
        landed(landing, hard: true)
    }

    override func holdPiece() {
        guard game.hold() else { return }
        haptics.pickedUp()
        SoundEffects.shared.play(.turn)
        refresh()
        refreshSides()
        if game.isOver { finish() }
    }

    override func advance(_ dt: Double) {
        if burstPause > 0 { burstPause -= dt; return }
        let before = (game.current, game.score)
        if let landing = game.advance(dt, fast: isFast) {
            landed(landing, hard: false)
        } else if game.current != before.0 {
            refresh()
            if game.score != before.1 { refreshHUD() }
        }
    }

    // MARK: Events

    private func landed(_ landing: DropGame.Landing, hard: Bool) {
        pieceLanded()
        let count = landing.cleared.count
        if count > 0 {
            burstPause = 0.22
            for (row, colors) in landing.cleared {
                for (col, color) in colors.enumerated() { burst(row: row, col: col, color: theme.pieceColor(color)) }
            }
            haptics.cleared(lines: count)
            // Four rows at once, the most there is, gets the biggest chime.
            SoundEffects.shared.cleared(lines: count == 4 ? PieceCatalog.maxLinesInOneMove : count)
            let middle = landing.cleared.map { point(row: $0.row, col: 0).y }.reduce(0, +) / CGFloat(count)
            floatText("+\(landing.points.formatted())", at: CGPoint(x: field.midX, y: middle), size: 22 + 6 * CGFloat(count),
                      color: count == 4 ? UIColor(hex: 0xFFB800) : theme.accent)
        } else {
            if hard { haptics.cleared(lines: 1) } else { haptics.placed() }
            SoundEffects.shared.play(.land)
        }
        if landing.leveledUp {
            Music.shared.setLevel(game.level)
            SoundEffects.shared.play(.levelUp)
            floatText("Level \(game.level)", at: CGPoint(x: field.midX, y: field.maxY - field.height * 0.3), size: 30, color: theme.primaryText)
        }
        refresh()
        refreshSides()
        refreshHUD()
        if game.isOver { finish() } else { onChanged?() }
    }

    private func burst(row: Int, col: Int, color: UIColor) {
        let block = makeBlock(color: color, metrics: metrics, skinned: false)
        block.position = point(row: row, col: col)
        effectLayer.addChild(block)
        // Rows open up from the middle.
        let delay = Double(abs(CGFloat(col) - 4.5)) * 0.018
        block.run(.sequence([.wait(forDuration: delay), .scale(to: 1.15, duration: 0.05),
                             .group([.scale(to: 0.1, duration: 0.2), .fadeOut(withDuration: 0.2),
                                     .rotate(byAngle: col < 5 ? 1 : -1, duration: 0.2)]), .removeFromParent()]))
    }

    // MARK: Drawing

    private var metrics: BlockMetrics { BlockMetrics(cell: cell, scale: view?.contentScaleFactor ?? 3) }

    /// `row` counts the hidden rows too.
    private func point(row: Int, col: Int) -> CGPoint {
        CGPoint(x: field.minX + (CGFloat(col) + 0.5) * cell,
                y: field.maxY - (CGFloat(row - DropGame.hiddenRows) + 0.5) * cell)
    }

    override func buildField() {
        cell = field.width / CGFloat(DropGame.columns)
        boardLayer.removeAllChildren()
        pieceLayer.removeAllChildren()
        squares = []

        let back = SKShapeNode(rect: field.insetBy(dx: -5, dy: -5), cornerRadius: 12)
        back.fillColor = theme.boardBackground
        back.strokeColor = .clear
        back.zPosition = -1
        boardLayer.addChild(back)
        for row in DropGame.hiddenRows..<DropGame.rows {
            for col in 0..<DropGame.columns {
                let empty = makeBlock(color: theme.emptyCell, metrics: metrics, skinned: false)
                empty.position = point(row: row, col: col)
                boardLayer.addChild(empty)
                let square = makeBlock(color: .white, metrics: metrics, skinned: false)
                square.position = empty.position
                square.zPosition = 1
                square.isHidden = true
                boardLayer.addChild(square)
                squares.append(square)
            }
        }
        func four(alpha: CGFloat, z: CGFloat) -> [SKSpriteNode] {
            (0..<4).map { _ in
                let node = makeBlock(color: .white, metrics: metrics, skinned: false)
                node.alpha = alpha
                node.zPosition = z
                pieceLayer.addChild(node)
                return node
            }
        }
        ghostNodes = four(alpha: 0.28, z: 0)
        pieceNodes = four(alpha: 1, z: 1)
        refresh()
        refreshSides()
    }

    private func refresh() {
        guard squares.count == DropGame.visibleRows * DropGame.columns else { return }
        for (i, node) in squares.enumerated() {
            let color = game.color(row: i / DropGame.columns + DropGame.hiddenRows, col: i % DropGame.columns)
            node.isHidden = color == nil
            if let color { node.color = theme.pieceColor(color) }
        }
        let color = theme.pieceColor(game.current.shape.rawValue)
        for (nodes, piece) in [(ghostNodes, game.ghost), (pieceNodes, game.current)] {
            for (node, c) in zip(nodes, piece.cells) {
                node.position = point(row: c.row, col: c.col)
                node.color = color
                // Rows above the well stay out of sight.
                node.isHidden = c.row < DropGame.hiddenRows || game.isOver
            }
        }
    }

    private func refreshSides() {
        sideLayer.removeAllChildren()
        let r = headerRect, labelY = r.maxY - 7, y = r.minY + 22, small: CGFloat = 13
        sideLayer.addChild(sideLabel("HOLD", at: CGPoint(x: r.minX + 30, y: labelY)))
        if let held = game.held {
            let node = previewNode(held, color: theme.pieceColor(held.rawValue), cell: small, at: CGPoint(x: r.minX + 30, y: y))
            node.alpha = game.canHold ? 1 : 0.35
            sideLayer.addChild(node)
        }
        sideLayer.addChild(sideLabel("NEXT", at: CGPoint(x: r.maxX - 24, y: labelY)))
        for (i, shape) in game.upcoming.prefix(2).enumerated() {
            let node = previewNode(shape, color: theme.pieceColor(shape.rawValue), cell: i == 0 ? small : 8,
                                   at: CGPoint(x: r.maxX - (i == 0 ? 26 : 76), y: y))
            node.alpha = i == 0 ? 1 : 0.7
            sideLayer.addChild(node)
        }
    }
}

extension Theme {
    /// Seven colors for the seven falling shapes: the palette's six and a soft green.
    func pieceColor(_ index: Int) -> UIColor {
        index < pieceColors.count ? pieceColors[index] : UIColor(hex: background.isDark ? 0x8FD66B : 0x6CBF45)
    }
}
