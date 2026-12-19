//
//  ArcadeScene.swift
//  Block Blurst
//
//  What Block Drop and Sand Blurst share: layout, the score row, pausing, and turning
//  touches into moves. Each game subclasses it to draw its board and apply the moves.
//
//  Drag sideways to steer, tap to turn (left half of the screen turns the other way), pull
//  down to fall faster, flick down to drop. Block Drop also holds a piece with a swipe up.
//

import SpriteKit

class ArcadeScene: SKScene {
    // MARK: Outputs

    /// Called when the game should be saved (a piece landed, a new game started).
    var onChanged: (() -> Void)?
    var onGameOver: (() -> Void)?

    // MARK: Inputs

    var bestScore = 0 { didSet { refreshHUD() } }
    var safeInsets: UIEdgeInsets = .zero { didSet { if safeInsets != oldValue { layoutScene() } } }
    var dragMultiplier: CGFloat = 1

    // MARK: For subclasses

    var theme: Theme { Theme.current }
    let haptics = Haptics()
    let boardLayer = SKNode()
    let pieceLayer = SKNode()
    let effectLayer = SKNode()
    let sideLayer = SKNode()
    /// The playing field on screen.
    private(set) var field: CGRect = .zero
    /// Full width of the rows above the field, and the middle of the preview row.
    private(set) var headerRect: CGRect = .zero
    /// The player is pulling the piece down.
    private(set) var isFast = false
    private(set) var isRunning = false

    // Overridden by each game.
    var kind: GameKind { .drop }
    /// Width ÷ height of the field.
    var fieldAspect: CGFloat { 0.5 }
    /// Sideways finger travel for one `steer` step.
    var steerDistance: CGFloat { 20 }
    var score: Int { 0 }
    var isOver: Bool { false }
    /// A game that has begun and isn't over.
    var isResumable: Bool { false }
    var infoText: String { "" }
    var canHold: Bool { false }
    func steer(_ steps: Int) {}
    func turnPiece(clockwise: Bool) {}
    func dropPiece() {}
    func holdPiece() {}
    func advance(_ dt: Double) {}
    func buildField() {}
    func startNewGame(best: Int) {}
    func saveNow() {}
    var isNewBest: Bool { false }

    // MARK: Private

    private let hudLayer = SKNode()
    private let overlay = SKNode()
    private let scoreLabel = SKLabelNode()
    private let bestLabel = SKLabelNode()
    private let infoLabel = SKLabelNode()
    private var lastTime: TimeInterval?

    private enum Axis { case undecided, sideways, vertical }
    private struct Finger {
        let touch: UITouch
        let start: CGPoint
        let began: TimeInterval
        var axis = Axis.undecided
        /// Sideways travel already turned into steps.
        var steered: CGFloat = 0
        /// A piece landed while pulling down: wait for a new touch before speeding up the next.
        var spent = false
    }
    private var finger: Finger?

    // MARK: Setup

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        for (layer, z) in [(boardLayer, 0), (pieceLayer, 2), (sideLayer, 4), (hudLayer, 5), (effectLayer, 8),
                           (overlay, 12)] as [(SKNode, CGFloat)] {
            layer.zPosition = z
            addChild(layer)
        }
        for label in [scoreLabel, bestLabel, infoLabel] {
            // Baseline, so text doesn't shift when it gains a comma or a tall letter.
            label.verticalAlignmentMode = label === infoLabel ? .center : .baseline
            hudLayer.addChild(label)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        SoundEffects.shared.prepare()
        layoutScene()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        finger = nil
        isFast = false
        layoutScene()
    }

    func themeDidChange() { layoutScene() }

    func layoutScene() {
        guard size.width > 0, size.height > 0, view != nil else { return }
        backgroundColor = theme.background
        let top = size.height - safeInsets.top - 4
        let bottom = safeInsets.bottom + 14
        let scoreRow: CGFloat = 62, sideRow: CGFloat = 62
        let available = CGSize(width: size.width - safeInsets.left - safeInsets.right - 32,
                               height: top - scoreRow - sideRow - 10 - bottom)
        let height = max(80, min(available.height, available.width / fieldAspect))
        let width = height * fieldAspect
        let centerX = safeInsets.left + (size.width - safeInsets.left - safeInsets.right) / 2
        field = CGRect(x: centerX - width / 2, y: bottom + (available.height - height) / 2, width: width, height: height)
        let headerWidth = min(available.width, max(width, 330))
        headerRect = CGRect(x: centerX - headerWidth / 2, y: field.maxY + 10, width: headerWidth, height: sideRow)

        bestLabel.position = CGPoint(x: centerX, y: headerRect.maxY + scoreRow - 19)
        scoreLabel.position = CGPoint(x: centerX, y: headerRect.maxY + scoreRow - 54)
        infoLabel.position = CGPoint(x: centerX, y: headerRect.midY)
        refreshHUD()
        buildField()
        if overlay.children.isEmpty == false { showReady() }
    }

    func refreshHUD() {
        func text(_ string: String, size: CGFloat, weight: UIFont.Weight, color: UIColor) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color])
        }
        bestLabel.attributedText = text("BEST \(max(bestScore, score).formatted())", size: 13, weight: .bold, color: theme.secondaryText)
        scoreLabel.attributedText = text(score.formatted(), size: 34, weight: .heavy, color: theme.primaryText)
        infoLabel.numberOfLines = 2
        let info = NSMutableAttributedString(attributedString: text(infoText, size: 13, weight: .bold, color: theme.secondaryText))
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineSpacing = 3
        info.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: info.length))
        infoLabel.attributedText = info
    }

    // MARK: Pausing

    /// Stops the clock and waits for a tap. Used at the start, after the menu, and after Settings.
    func waitForTap() {
        isRunning = false
        finger = nil
        isFast = false
        lastTime = nil
        runningChanged()
        if isOver { overlay.removeAllChildren() } else { showReady() }
    }

    private func begin() {
        overlay.removeAllChildren()
        isRunning = true
        lastTime = nil
        haptics.prepare()
        runningChanged()
    }

    /// For subclasses that need to know (music).
    func runningChanged() {}

    private func showReady() {
        overlay.removeAllChildren()
        let shade = SKShapeNode(rect: field.insetBy(dx: -4, dy: -4), cornerRadius: 14)
        shade.fillColor = theme.background.withAlphaComponent(0.86)
        shade.strokeColor = .clear
        overlay.addChild(shade)

        var lines = [("Drag", "steer"), ("Tap", "turn"), ("Pull down", "faster"), ("Flick down", "drop")]
        if canHold { lines.append(("Swipe up", "hold")) }
        let rowHeight: CGFloat = 28
        let blockHeight = CGFloat(lines.count) * rowHeight + 70
        var y = field.midY + blockHeight / 2 - 18

        let title = SKLabelNode(attributedText: NSAttributedString(
            string: isResumable ? "Tap to keep going" : "Tap to start",
            attributes: [.font: UIFont.systemFont(ofSize: 25, weight: .heavy), .foregroundColor: theme.primaryText]))
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: field.midX, y: y)
        if title.frame.width > field.width - 16 { title.setScale((field.width - 16) / title.frame.width) }
        if !UIAccessibility.isReduceMotionEnabled {
            title.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 0.8), .fadeAlpha(to: 1, duration: 0.8)])))
        }
        overlay.addChild(title)
        y -= 52
        for (gesture, effect) in lines {
            for (string, align, x, color) in [(gesture, SKLabelHorizontalAlignmentMode.right, field.midX + 8, theme.primaryText),
                                              (effect, .left, field.midX + 22, theme.secondaryText)] {
                let label = SKLabelNode(attributedText: NSAttributedString(
                    string: string, attributes: [.font: UIFont.systemFont(ofSize: 16, weight: .bold), .foregroundColor: color]))
                label.horizontalAlignmentMode = align
                label.verticalAlignmentMode = .baseline
                label.position = CGPoint(x: x, y: y - 6)
                overlay.addChild(label)
            }
            y -= rowHeight
        }
    }

    // MARK: Clock

    override func update(_ currentTime: TimeInterval) {
        defer { lastTime = currentTime }
        guard isRunning, !isOver, let lastTime else { return }
        advance(min(0.05, currentTime - lastTime))
    }

    /// Call when a piece lands, so a held pull-down doesn't rush the next one.
    func pieceLanded() {
        isFast = false
        finger?.spent = true
    }

    /// Call when the game ends: a short beat, then the card.
    func finish() {
        isRunning = false
        runningChanged()
        haptics.gameOver()
        SoundEffects.shared.play(.gameOver)
        onChanged?()
        run(.sequence([.wait(forDuration: 0.9), .run { [weak self] in
            guard let self, self.isOver else { return }
            self.onGameOver?()
        }]))
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, !isOver, finger == nil else { return }
        guard isRunning else { begin(); return }
        finger = Finger(touch: touch, start: touch.location(in: self), began: touch.timestamp)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isRunning, var f = finger, touches.contains(f.touch) else { return }
        let p = f.touch.location(in: self)
        let dx = p.x - f.start.x, dy = p.y - f.start.y
        if f.axis == .undecided, hypot(dx, dy) > 10 {
            f.axis = abs(dx) > abs(dy) ? .sideways : .vertical
        }
        if f.axis == .sideways {
            let distance = steerDistance / dragMultiplier
            let steps = Int(((dx - f.steered) / distance).rounded(.towardZero))
            if steps != 0 {
                f.steered += CGFloat(steps) * distance
                steer(steps)
            }
        }
        isFast = f.axis == .vertical && dy < -26 && !f.spent
        finger = f
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let f = finger, touches.contains(f.touch) else { return }
        finger = nil
        isFast = false
        guard isRunning else { return }
        let p = f.touch.location(in: self)
        let dx = p.x - f.start.x, dy = p.y - f.start.y
        let time = f.touch.timestamp - f.began
        if hypot(dx, dy) < 12, f.axis == .undecided, time < 0.4 {
            turnPiece(clockwise: p.x >= size.width / 2)
        } else if f.axis != .sideways, !f.spent, abs(dy) > 45, abs(dy) > abs(dx), time < 0.28 {
            if dy < 0 { dropPiece() } else if canHold { holdPiece() }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finger = nil
        isFast = false
    }

    // MARK: Effects

    func floatText(_ string: String, at point: CGPoint, size: CGFloat, color: UIColor) {
        let label = SKLabelNode(attributedText: NSAttributedString(string: string, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: color,
            .strokeColor: theme.background, .strokeWidth: -3]))
        label.position = point
        label.verticalAlignmentMode = .center
        label.setScale(0.6)
        effectLayer.addChild(label)
        label.run(.sequence([
            .scale(to: 1, duration: 0.14), .wait(forDuration: 0.45),
            .group([.moveBy(x: 0, y: 34, duration: 0.45), .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
    }

    /// A small preview of a shape, centered on `point`.
    func previewNode(_ shape: FallingShape, color: UIColor, cell: CGFloat, at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = point
        let cells = shape.cells(turns: 0)
        let midRow = CGFloat(cells.map(\.row).min()! + cells.map(\.row).max()!) / 2
        let midCol = CGFloat(cells.map(\.col).min()! + cells.map(\.col).max()!) / 2
        let metrics = BlockMetrics(cell: cell, scale: view?.contentScaleFactor ?? 3)
        for c in cells {
            let block = makeBlock(color: color, metrics: metrics, skinned: false)
            block.position = CGPoint(x: (CGFloat(c.col) - midCol) * cell, y: (midRow - CGFloat(c.row)) * cell)
            node.addChild(block)
        }
        return node
    }

    func sideLabel(_ string: String, at point: CGPoint) -> SKLabelNode {
        let label = SKLabelNode(attributedText: NSAttributedString(string: string, attributes: [
            .font: UIFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: theme.secondaryText, .kern: 1]))
        label.verticalAlignmentMode = .baseline
        label.position = CGPoint(x: point.x, y: point.y - 4)
        return label
    }
}
