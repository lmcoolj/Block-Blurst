//
//  GameScene.swift
//  Block Blurst
//
//  Draws the board, the tray and the score, and turns touches into moves.
//  All rules live in `Game` (Core); this scene only renders its state and
//  animates what each `MoveResult` says happened.
//

import SpriteKit
import os

final class GameScene: SKScene {
    // MARK: Outputs

    /// Called after every state change (a move, a new game). Used for autosave.
    var onGameChanged: ((Game) -> Void)?
    /// Called once the final move's animations have played.
    var onGameOver: ((Game) -> Void)?

    // MARK: State

    private(set) var game: Game
    var bestScore: Int = 0 { didSet { updateHUD() } }
    var safeInsets: UIEdgeInsets = .zero { didSet { if safeInsets != oldValue { layoutScene() } } }

    private var theme: Theme { Theme.current }
    private var metrics = BlockMetrics(cell: 40, scale: 2)
    private var gridOrigin: CGPoint = .zero      // top-left corner of cell (0,0)
    private var boardRect: CGRect = .zero
    /// Where each tray slot's piece rests.
    private var traySlotCenters: [CGPoint] = Array(repeating: .zero, count: Game.traySize)
    /// Wide windows (iPad landscape, wide multitasking windows) put the tray beside the board.
    private var isWideLayout = false
    /// The player's layout choice (iPad). Changing it re-lays out the scene at once.
    var layoutPreference: BoardLayout = .automatic {
        didSet { if layoutPreference != oldValue { cancelDrag(animated: false); layoutScene() } }
    }
    private var trayScale: CGFloat = 0.5

    private let boardLayer = SKNode()
    private let blockLayer = SKNode()
    private let ghostLayer = SKNode()
    private let trayLayer = SKNode()
    private let hudLayer = SKNode()
    private let effectLayer = SKNode()

    private var blockNodes: [Int: SKSpriteNode] = [:]
    private var trayNodes: [PieceNode?] = Array(repeating: nil, count: Game.traySize)
    private let scoreLabel = SKLabelNode()
    private let bestLabel = SKLabelNode()

    private struct Drag {
        let node: PieceNode
        let touch: UITouch
        /// Where the finger first touched; movement from here is scaled by `dragMultiplier`.
        let start: CGPoint
        var origin: Cell?
    }
    /// Drag sensitivity: how far a piece moves per point of finger movement (1 = follows the finger).
    var dragMultiplier: CGFloat = 1
    private var drag: Drag?
    private let haptics = Haptics()
    /// Blocks currently tinted because the dragged piece would clear their line.
    private var previewTinted: [Int] = []

    /// Empty-cell sprites in board order, and the board's backing shape (for the rainbow).
    private var emptyCellNodes: [SKSpriteNode] = []
    private var boardBackgroundNode: SKShapeNode?
    /// Clean-board celebration: everything cycles through the rainbow for a few seconds.
    private var rainbowStart: TimeInterval?
    private var rainbowRequested = false
    private static let rainbowDuration: TimeInterval = 3

    #if DEBUG
    private let perfLog = Logger(subsystem: "BlockBlurst", category: "perf")
    #endif

    // MARK: Setup

    init(size: CGSize, game: Game) {
        self.game = game
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        for (layer, z) in [(boardLayer, 0), (blockLayer, 2), (ghostLayer, 3), (trayLayer, 5),
                           (hudLayer, 5), (effectLayer, 8)] as [(SKNode, CGFloat)] {
            layer.zPosition = z
            addChild(layer)
        }
        hudLayer.addChild(scoreLabel)
        hudLayer.addChild(bestLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        layoutScene()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        cancelDrag(animated: false)
        layoutScene()
    }

    // MARK: Rainbow

    override func update(_ currentTime: TimeInterval) {
        if rainbowRequested {
            rainbowRequested = false
            rainbowStart = currentTime
        }
        guard let start = rainbowStart else { return }
        let elapsed = (currentTime - start) * Double(speed)
        let duration = GameScene.rainbowDuration
        guard elapsed < duration else {
            rainbowStart = nil
            restoreThemeColors()
            return
        }
        // Ease in over 0.3 s, hold, ease out over the last 0.6 s.
        let strength = CGFloat(min(1, elapsed / 0.3, (duration - elapsed) / 0.6))
        // With Reduce Motion on, the rainbow stays put instead of sweeping.
        let phase = UIAccessibility.isReduceMotionEnabled ? 0 : elapsed * 0.7
        let dark = theme.background.isDark

        func hue(_ offset: Double) -> CGFloat {
            CGFloat((phase + offset).truncatingRemainder(dividingBy: 1))
        }
        func diagonal(_ index: Int) -> Double { Double(index / Board.size + index % Board.size) * 0.055 }

        for (index, node) in emptyCellNodes.enumerated() {
            let rainbow = UIColor(hue: hue(diagonal(index)), saturation: dark ? 0.55 : 0.35,
                                  brightness: dark ? 0.42 : 0.96, alpha: 1)
            node.color = theme.emptyCell.mixed(with: rainbow, amount: strength)
        }
        for (index, block) in blockNodes {
            let base = game.board.colorIndex(at: Cell(index: index)).map(theme.color(forGroup:)) ?? block.color
            let rainbow = UIColor(hue: hue(diagonal(index)), saturation: 0.75, brightness: 1, alpha: 1)
            block.color = base.mixed(with: rainbow, amount: strength)
        }
        for node in trayNodes.compactMap({ $0 }) {
            let base = theme.color(forGroup: node.shape.colorIndex)
            for (i, block) in node.blocks.enumerated() {
                let rainbow = UIColor(hue: hue(Double(node.slot) * 0.33 + Double(i) * 0.06),
                                      saturation: 0.75, brightness: 1, alpha: 1)
                block.color = base.mixed(with: rainbow, amount: strength)
            }
        }
        boardBackgroundNode?.fillColor = theme.boardBackground.mixed(
            with: UIColor(hue: hue(0.5), saturation: dark ? 0.45 : 0.18, brightness: dark ? 0.24 : 0.97, alpha: 1),
            amount: strength)
        backgroundColor = theme.background.mixed(
            with: UIColor(hue: hue(0.25), saturation: dark ? 0.4 : 0.12, brightness: dark ? 0.16 : 0.98, alpha: 1),
            amount: strength)
        updateHUD(scoreColor: theme.primaryText.mixed(
            with: UIColor(hue: hue(0), saturation: 0.8, brightness: dark ? 1 : 0.85, alpha: 1), amount: strength))
    }

    /// Puts every color back to the theme after the rainbow.
    private func restoreThemeColors() {
        for node in emptyCellNodes { node.color = theme.emptyCell }
        for (index, block) in blockNodes {
            if let group = game.board.colorIndex(at: Cell(index: index)) { block.color = theme.color(forGroup: group) }
        }
        for node in trayNodes.compactMap({ $0 }) {
            for block in node.blocks { block.color = theme.color(forGroup: node.shape.colorIndex) }
        }
        boardBackgroundNode?.fillColor = theme.boardBackground
        backgroundColor = theme.background
        updateHUD()
    }

    /// Redraws everything with `Theme.current` (after a light/dark change).
    func themeDidChange() {
        cancelDrag(animated: false)
        layoutScene()
    }

    /// Replaces the current game (restart or resume) and redraws everything.
    func show(_ newGame: Game) {
        cancelDrag(animated: false)
        rainbowStart = nil
        game = newGame
        layoutScene()
        onGameChanged?(game)
    }

    // MARK: Layout

    private func layoutScene() {
        guard size.width > 0, size.height > 0 else { return }
        backgroundColor = theme.background
        let scale = view?.contentScaleFactor ?? 2

        /// Board side → (cell, padding, side), snapped to whole points.
        func boardMetrics(_ boardSide: CGFloat) -> (cell: CGFloat, padding: CGFloat, side: CGFloat) {
            let padding = (boardSide * 0.025).rounded()
            let cell = ((boardSide - padding * 2) / CGFloat(Board.size)).rounded(.down)
            return (cell, padding, cell * CGFloat(Board.size) + padding * 2)
        }

        let left = safeInsets.left, right = size.width - safeInsets.right
        let top = size.height - safeInsets.top
        let bottom = safeInsets.bottom
        switch layoutPreference {
        case .automatic: isWideLayout = size.width > size.height * 1.05
        case .stacked: isWideLayout = false
        case .sideBySide: isWideLayout = true
        }

        if isWideLayout {
            // Board on the left; score and a vertical tray in a column on the right.
            let topBar: CGFloat = 56          // room for the home and settings buttons
            let margin: CGFloat = 20, gap: CGFloat = 36
            let availableHeight = top - topBar - bottom - margin
            let availableWidth = right - left - margin * 2
            let columnRatio: CGFloat = 0.55
            let m = boardMetrics(min(760, availableHeight, (availableWidth - gap) / (1 + columnRatio)).rounded(.down))
            metrics = BlockMetrics(cell: m.cell, scale: scale)

            let columnWidth = m.side * columnRatio
            let groupWidth = m.side + gap + columnWidth
            let x0 = left + (right - left - groupWidth) / 2
            let y0 = bottom + margin + (availableHeight - m.side) / 2
            boardRect = CGRect(x: x0, y: y0, width: m.side, height: m.side)
            gridOrigin = CGPoint(x: boardRect.minX + m.padding, y: boardRect.maxY - m.padding)

            let columnX = boardRect.maxX + gap + columnWidth / 2
            bestLabel.position = CGPoint(x: columnX, y: boardRect.maxY - 10)
            scoreLabel.position = CGPoint(x: columnX, y: boardRect.maxY - 52)

            let hudHeight: CGFloat = 96
            let trayTop = boardRect.maxY - hudHeight
            let slotHeight = (trayTop - boardRect.minY) / CGFloat(Game.traySize)
            traySlotCenters = (0..<Game.traySize).map { slot in
                CGPoint(x: columnX, y: trayTop - slotHeight * (CGFloat(slot) + 0.5))
            }
            trayScale = min(0.62, (slotHeight * 0.84) / (5 * m.cell), (columnWidth * 0.84) / (5 * m.cell))
        } else {
            let sideMargin: CGFloat = 14
            let hudHeight: CGFloat = 96
            let available = top - bottom - hudHeight

            // The tray needs roughly 40% of the board's height below it. On iPad the board
            // is capped so pieces stay a comfortable size.
            let m = boardMetrics(min(720, right - left - sideMargin * 2, available / 1.42).rounded(.down))
            metrics = BlockMetrics(cell: m.cell, scale: scale)

            let trayHeight = m.side * 0.42
            let spare = max(0, available - m.side - trayHeight)
            // Share leftover height on tall screens: a little above the board, a little more
            // between board and tray, and the rest under the tray so it sits within thumb reach
            // without floating halfway down an empty screen.
            let boardTop = top - hudHeight - spare * 0.25
            boardRect = CGRect(x: (left + right - m.side) / 2, y: boardTop - m.side, width: m.side, height: m.side)
            gridOrigin = CGPoint(x: boardRect.minX + m.padding, y: boardRect.maxY - m.padding)

            let trayY = boardRect.minY - trayHeight / 2 - spare * 0.3
            // Slots spread across the board's width (the full width on iPhone).
            let trayLeft = min(left, boardRect.minX), trayWidth = max(right, boardRect.maxX) - trayLeft
            let spread = min(trayWidth, m.side + sideMargin * 2)
            let start = (left + right - spread) / 2
            traySlotCenters = (0..<Game.traySize).map { slot in
                CGPoint(x: start + spread * (CGFloat(slot) + 0.5) / CGFloat(Game.traySize), y: trayY)
            }
            trayScale = min(0.62, (spread / 3 * 0.84) / (5 * m.cell))

            scoreLabel.position = CGPoint(x: (left + right) / 2, y: top - 64)
            bestLabel.position = CGPoint(x: (left + right) / 2, y: top - 22)
        }

        scoreLabel.verticalAlignmentMode = .center
        bestLabel.verticalAlignmentMode = .center
        updateHUD()

        rebuildBoard()
        rebuildTray(animated: false)
    }

    private func cellCenter(_ cell: Cell) -> CGPoint {
        CGPoint(x: gridOrigin.x + (CGFloat(cell.col) + 0.5) * metrics.cell,
                y: gridOrigin.y - (CGFloat(cell.row) + 0.5) * metrics.cell)
    }

    private func traySlotCenter(_ slot: Int) -> CGPoint { traySlotCenters[slot] }

    /// The tray slot a touch picks up from: anywhere on the tray's side of the board,
    /// nearest slot wins.
    private func traySlot(at point: CGPoint) -> Int? {
        let inTray = isWideLayout ? point.x > boardRect.maxX + 8 : point.y < boardRect.minY
        guard inTray else { return nil }
        return traySlotCenters.indices.min { a, b in
            hypot(traySlotCenters[a].x - point.x, traySlotCenters[a].y - point.y)
                < hypot(traySlotCenters[b].x - point.x, traySlotCenters[b].y - point.y)
        }
    }

    private func rebuildBoard() {
        boardLayer.removeAllChildren()
        blockLayer.removeAllChildren()
        ghostLayer.removeAllChildren()
        blockNodes.removeAll()
        previewTinted.removeAll()

        let background = SKShapeNode(rect: boardRect, cornerRadius: metrics.cell * 0.3)
        background.fillColor = theme.boardBackground
        background.strokeColor = .clear
        boardLayer.addChild(background)
        boardBackgroundNode = background
        emptyCellNodes.removeAll()

        for index in 0..<Board.cellCount {
            let cell = Cell(index: index)
            let empty = makeBlock(color: theme.emptyCell, metrics: metrics)
            emptyCellNodes.append(empty)
            empty.position = cellCenter(cell)
            empty.zPosition = 1
            boardLayer.addChild(empty)
            if let colorIndex = game.board.colorIndex(at: cell) {
                addBlock(at: cell, colorIndex: colorIndex)
            }
        }
    }

    @discardableResult
    private func addBlock(at cell: Cell, colorIndex: Int) -> SKSpriteNode {
        let block = makeBlock(color: theme.color(forGroup: colorIndex), metrics: metrics)
        block.position = cellCenter(cell)
        blockLayer.addChild(block)
        blockNodes[cell.index] = block
        return block
    }

    private func rebuildTray(animated: Bool) {
        trayLayer.removeAllChildren()
        for slot in 0..<Game.traySize {
            trayNodes[slot] = nil
            guard let shape = game.shape(inSlot: slot) else { continue }
            let node = PieceNode(shape: shape, slot: slot,
                                 color: theme.color(forGroup: shape.colorIndex), metrics: metrics)
            node.position = traySlotCenter(slot)
            trayLayer.addChild(node)
            trayNodes[slot] = node
            if animated {
                node.setScale(0)
                node.run(.sequence([.wait(forDuration: 0.05 * Double(slot)),
                                    .scale(to: trayScale, duration: 0.16)]))
            } else {
                node.setScale(trayScale)
            }
        }
        updateTrayDimming()
    }

    /// Pieces that cannot fit anywhere right now are drawn faded.
    private func updateTrayDimming() {
        for node in trayNodes.compactMap({ $0 }) {
            node.dimmed = !game.board.fitsAnywhere(node.shape)
        }
    }

    private func updateHUD(scoreColor: UIColor? = nil) {
        scoreLabel.attributedText = NSAttributedString(string: game.score.formatted(), attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold),
            .foregroundColor: scoreColor ?? theme.primaryText,
        ])
        bestLabel.attributedText = NSAttributedString(string: "BEST  \(max(bestScore, game.score).formatted())", attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: theme.secondaryText,
            .kern: 1.2,
        ])
    }

    // MARK: Touch handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drag == nil, !game.isOver, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard let slot = traySlot(at: point), let node = trayNodes[slot] else { return }

        node.removeAllActions()
        node.alpha = 1
        node.zPosition = 10
        drag = Drag(node: node, touch: touch, start: point, origin: nil)
        haptics.prepare()
        node.run(.scale(to: 1, duration: 0.08))
        updateDrag(to: point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drag, touches.contains(drag.touch) else { return }
        updateDrag(to: drag.touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drag, touches.contains(drag.touch) else { return }
        updateDrag(to: drag.touch.location(in: self))
        if let origin = self.drag?.origin {
            commit(slot: drag.node.slot, at: origin)
        } else {
            cancelDrag(animated: true)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drag, touches.contains(drag.touch) else { return }
        cancelDrag(animated: true)
    }

    /// The piece floats above the finger so it is never hidden under it.
    private func liftedPosition(for finger: CGPoint, shape: Shape) -> CGPoint {
        CGPoint(x: finger.x, y: finger.y + CGFloat(shape.height) * metrics.cell / 2 + metrics.cell * 1.1)
    }

    private func updateDrag(to touchPoint: CGPoint) {
        guard var current = drag else { return }
        let node = current.node
        // Scale the finger's travel from where it started, keeping the piece on screen.
        let finger = CGPoint(
            x: min(max(current.start.x + (touchPoint.x - current.start.x) * dragMultiplier, 0), size.width),
            y: min(max(current.start.y + (touchPoint.y - current.start.y) * dragMultiplier, 0), size.height))
        let position = liftedPosition(for: finger, shape: node.shape)
        node.position = position

        // Snap: the board cell under the center of the piece's top-left cell.
        let corner = position + PieceNode.offset(of: Cell(row: 0, col: 0), in: node.shape, cell: metrics.cell)
        let col = Int(((corner.x - gridOrigin.x) / metrics.cell).rounded(.down))
        let row = Int(((gridOrigin.y - corner.y) / metrics.cell).rounded(.down))
        let origin = Cell(row: row, col: col)
        let valid = game.canPlace(slot: node.slot, at: origin) ? origin : nil

        if valid != current.origin {
            current.origin = valid
            drag = current
            showPreview(for: node.shape, at: valid)
        }
    }

    func cancelDrag(animated: Bool = true) {
        guard let drag else { return }
        self.drag = nil
        showPreview(for: drag.node.shape, at: nil)
        let node = drag.node
        node.removeAllActions()
        let home = traySlotCenter(node.slot)
        if animated {
            node.run(.group([.move(to: home, duration: 0.16), .scale(to: trayScale, duration: 0.16)])) {
                node.zPosition = 0
            }
        } else {
            node.position = home
            node.setScale(trayScale)
            node.zPosition = 0
        }
    }

    // MARK: Preview

    private func showPreview(for shape: Shape, at origin: Cell?) {
        ghostLayer.removeAllChildren()
        for index in previewTinted {
            if let block = blockNodes[index], let colorIndex = game.board.colorIndex(at: Cell(index: index)) {
                block.color = theme.color(forGroup: colorIndex)
            }
        }
        previewTinted.removeAll()
        guard let origin, let pieceMask = shape.mask(at: origin) else { return }

        let color = theme.color(forGroup: shape.colorIndex)
        for cell in shape.cells {
            let ghost = makeBlock(color: color, metrics: metrics)
            ghost.alpha = 0.4
            ghost.position = cellCenter(Cell(row: origin.row + cell.row, col: origin.col + cell.col))
            ghostLayer.addChild(ghost)
        }

        // Lines this move would complete: tint their blocks with the piece's color.
        let lines = Bitboard.fullLinesMask(game.board.mask | pieceMask)
        guard lines != 0 else { return }
        for index in 0..<Board.cellCount where lines & Bitboard.bit(index) != 0 {
            if let block = blockNodes[index] {
                block.color = color
                previewTinted.append(index)
            } else {
                ghostLayer.children.first { $0.position == cellCenter(Cell(index: index)) }?.alpha = 0.75
            }
        }
    }

    // MARK: Moves

    private func commit(slot: Int, at origin: Cell) {
        guard let dragged = drag else { return }
        drag = nil
        showPreview(for: dragged.node.shape, at: nil)

        let started = CACurrentMediaTime()
        guard let result = game.place(slot: slot, at: origin) else {
            drag = dragged
            cancelDrag(animated: true)
            return
        }
        #if DEBUG
        let ms = (CACurrentMediaTime() - started) * 1000
        perfLog.notice("move took \(ms, format: .fixed(precision: 3)) ms (new tray: \(result.dealtNewTray))")
        #endif

        dragged.node.removeFromParent()
        trayNodes[slot] = nil

        let placedCenters = result.change.placedCells.map(cellCenter)
        let pieceCenter = CGPoint(x: placedCenters.map(\.x).reduce(0, +) / CGFloat(placedCenters.count),
                                  y: placedCenters.map(\.y).reduce(0, +) / CGFloat(placedCenters.count))

        // Placed blocks drop in and settle with a tiny bounce.
        for cell in result.change.placedCells {
            let block = addBlock(at: cell, colorIndex: result.shape.colorIndex)
            block.setScale(1.1)
            let down = SKAction.scale(to: 0.95, duration: 0.07)
            down.timingMode = .easeIn
            let up = SKAction.scale(to: 1, duration: 0.08)
            up.timingMode = .easeOut
            block.run(.sequence([down, up]))
        }

        // Cleared blocks burst outward in a quick wave that starts at the placed piece.
        for cleared in result.change.clearedCells {
            guard let block = blockNodes.removeValue(forKey: cleared.cell.index) else { continue }
            let center = cellCenter(cleared.cell)
            let distance = hypot(center.x - pieceCenter.x, center.y - pieceCenter.y) / metrics.cell
            let delay = 0.04 + Double(distance) * 0.018
            block.removeAllActions()
            block.zPosition = 1
            let swell = SKAction.scale(to: 1.28, duration: 0.15)
            swell.timingMode = .easeOut
            block.run(.sequence([
                .wait(forDuration: delay),
                .group([swell, .fadeOut(withDuration: 0.15)]),
                .removeFromParent(),
            ]))
            burstShards(at: center, color: theme.color(forGroup: cleared.colorIndex), delay: delay)
        }

        let lines = result.change.linesCleared
        if lines > 0 {
            haptics.cleared(lines: lines)
            floatPoints(result.clearPoints, lines: lines, at: pieceCenter)
            if result.clearedBoard {
                celebrateBoardClear(result.boardClearPoints)
                rainbowRequested = true
            }
        } else {
            haptics.placed()
        }
        if result.points > 0 { popScore() }

        updateHUD()
        if result.dealtNewTray {
            rebuildTray(animated: true)
        } else {
            updateTrayDimming()
        }
        onGameChanged?(game)

        if result.isGameOver {
            // Let the last move finish, then fade the board so the end reads clearly.
            run(.wait(forDuration: 0.35)) { [weak self] in
                guard let self else { return }
                self.haptics.gameOver()
                for (index, block) in self.blockNodes {
                    let row = Double(index / Board.size)
                    block.run(.sequence([.wait(forDuration: row * 0.025), .fadeAlpha(to: 0.4, duration: 0.2)]))
                }
                for node in self.trayNodes.compactMap({ $0 }) { node.run(.fadeAlpha(to: 0.2, duration: 0.2)) }
            }
            run(.wait(forDuration: 0.9)) { [weak self] in
                guard let self else { return }
                self.onGameOver?(self.game)
            }
        }
    }
}

// MARK: - Effects

extension GameScene {
    /// Three small shards fly out of a cleared block, spin and fade.
    fileprivate func burstShards(at point: CGPoint, color: UIColor, delay: TimeInterval) {
        let side = max(4, metrics.block * 0.26)
        for _ in 0..<3 {
            let shard = SKSpriteNode(color: color, size: CGSize(width: side, height: side))
            shard.position = point
            shard.alpha = 0
            effectLayer.addChild(shard)
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let reach = metrics.cell * CGFloat.random(in: 0.7...1.3)
            let move = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.32)
            move.timingMode = .easeOut
            shard.run(.sequence([
                .wait(forDuration: delay),
                .fadeIn(withDuration: 0),
                .group([move,
                        .rotate(byAngle: CGFloat.random(in: -3...3), duration: 0.32),
                        .scale(to: 0.3, duration: 0.32),
                        .sequence([.wait(forDuration: 0.12), .fadeOut(withDuration: 0.2)])]),
                .removeFromParent(),
            ]))
        }
    }

    /// "+300" rises from where lines were cleared; bigger clears get bigger text.
    fileprivate func floatPoints(_ points: Int, lines: Int, at point: CGPoint) {
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: "+\(points.formatted())", attributes: [
            .font: UIFont.systemFont(ofSize: min(44, 24 + CGFloat(lines - 1) * 6), weight: .heavy),
            .foregroundColor: theme.primaryText,
        ])
        label.verticalAlignmentMode = .center
        // Keep the label on screen even when the clear is at the board's edge.
        let half = label.frame.width / 2 + 8
        label.position = CGPoint(x: min(max(point.x, half), size.width - half), y: point.y)
        label.setScale(0.6)
        effectLayer.addChild(label)
        let rise = SKAction.moveBy(x: 0, y: metrics.cell * 0.9, duration: 0.7)
        rise.timingMode = .easeOut
        label.run(.sequence([
            .group([rise,
                    .sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.1)]),
                    .sequence([.wait(forDuration: 0.45 + 0.08 * Double(lines)), .fadeOut(withDuration: 0.3)])]),
            .removeFromParent(),
        ]))
    }

    /// The whole board is empty: a bigger callout in the accent color.
    fileprivate func celebrateBoardClear(_ bonus: Int) {
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: "Clean board  +\(bonus.formatted())", attributes: [
            .font: UIFont.systemFont(ofSize: 30, weight: .heavy),
            .foregroundColor: theme.accent,
        ])
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
        label.alpha = 0
        label.setScale(0.5)
        effectLayer.addChild(label)
        let pop = SKAction.scale(to: 1.1, duration: 0.18)
        pop.timingMode = .easeOut
        label.run(.sequence([
            .wait(forDuration: 0.3),
            .group([.fadeIn(withDuration: 0.12), pop]),
            .scale(to: 1, duration: 0.12),
            .wait(forDuration: 0.7),
            .group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: metrics.cell * 0.5, duration: 0.3)]),
            .removeFromParent(),
        ]))
        run(.wait(forDuration: 0.3)) { [weak self] in self?.haptics.boardCleared() }
    }

    fileprivate func popScore() {
        scoreLabel.removeAction(forKey: "pop")
        scoreLabel.setScale(1)
        scoreLabel.run(.sequence([.scale(to: 1.12, duration: 0.07), .scale(to: 1, duration: 0.12)]), withKey: "pop")
    }
}

private func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
}
