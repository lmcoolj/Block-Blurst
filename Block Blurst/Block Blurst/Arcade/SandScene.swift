//
//  SandScene.swift
//  Block Blurst
//
//  Draws Sand Blurst: every grain is one pixel of a small picture that's redrawn each
//  frame and scaled up with hard edges. The rules live in `SandGame`.
//

import SpriteKit

final class SandScene: ArcadeScene {
    private(set) var game: SandGame
    private var bestBeforeGame: Int
    private let store: ArcadeStore<SandGame>
    private let saveQueue = DispatchQueue(label: "BlockBlurst.save.sand", qos: .utility)

    private let sand = SKSpriteNode()
    private var pixels = [UInt32](repeating: 0, count: SandGame.width * SandGame.height)
    /// Packed color for every grain value.
    private var palette = [UInt32](repeating: 0, count: 1 + SandGame.colorCount * SandGame.shadeCount)
    private let sparkle: SKTexture = BlockTexture.texture(side: 6, scale: 3)

    init(size: CGSize, best: Int, store: ArcadeStore<SandGame> = ArcadeStore(name: "sand-game")) {
        self.store = store
        let saved = store.load()
        game = saved?.game ?? SandGame(seed: SeededRNG.randomSeed())
        bestBeforeGame = saved?.bestBeforeGame ?? best
        #if DEBUG
        if DebugScenario.wantsPreparedArcade {
            game = SandGame(seed: 5, floorRows: ["22......33", "1133..2211", "000....000", "000....000"], first: .bar, color: 0)
        }
        #endif
        super.init(size: size)
        bestScore = best
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: ArcadeScene

    override var kind: GameKind { .sand }
    override var fieldAspect: CGFloat { CGFloat(SandGame.width) / CGFloat(SandGame.height) }
    /// Steering is grain by grain, so the piece glides with the finger.
    override var steerDistance: CGFloat { field.width / CGFloat(SandGame.width) }
    override var score: Int { game.score }
    override var isOver: Bool { game.isOver }
    override var isResumable: Bool { !game.isOver && (game.piecesPlaced > 0 || game.score > 0) }
    override var isNewBest: Bool { game.score > bestBeforeGame }
    override var infoText: String { "LEVEL \(game.level)\n\(game.clears) \(game.clears == 1 ? "CLEAR" : "CLEARS")" }

    override func startNewGame(best: Int) {
        game = SandGame(seed: SeededRNG.randomSeed())
        bestBeforeGame = best
        bestScore = best
        effectLayer.removeAllChildren()
        draw()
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
        let before = game.current.x / SandGame.grainsPerSquare
        game.move(by: steps)
        if game.current.x / SandGame.grainsPerSquare != before { haptics.snapped() }
    }

    override func turnPiece(clockwise: Bool) {
        guard game.turn(clockwise: clockwise) else { return }
        haptics.snapped()
        SoundEffects.shared.play(.turn)
    }

    override func dropPiece() {
        if let event = game.hardDrop() { handle(event) }
    }

    override func advance(_ dt: Double) {
        let before = game.score
        for event in game.advance(dt, fast: isFast) { handle(event) }
        if game.score != before { refreshHUD() }
        draw()
    }

    // MARK: Events

    private func handle(_ event: SandGame.Event) {
        switch event {
        case .landed:
            pieceLanded()
            haptics.placed()
            SoundEffects.shared.play(.pour)
            refreshSides()
            refreshHUD()
            if game.isOver { finish() } else { onChanged?() }
        case .connected(let count, let points, let leveledUp):
            haptics.cleared(lines: min(5, 2 + count / 900))
            SoundEffects.shared.play(.sandClear)
            let middle = game.clearing.reduce(0) { $0 + $1 / SandGame.width } / max(1, game.clearing.count)
            floatText("+\(points.formatted())", at: point(x: SandGame.width / 2, y: max(16, middle - 14)),
                      size: min(46, 26 + CGFloat(count) / 120), color: theme.primaryText)
            if leveledUp {
                SoundEffects.shared.play(.levelUp)
                floatText("Level \(game.level)", at: CGPoint(x: field.midX, y: field.maxY - field.height * 0.25), size: 30, color: theme.accent)
            }
            scatterSparkles()
            refreshHUD()
        case .cleared:
            onChanged?()
        }
    }

    /// A few grains fly off the connected path.
    private func scatterSparkles() {
        guard !UIAccessibility.isReduceMotionEnabled, !game.clearing.isEmpty else { return }
        for _ in 0..<36 {
            let i = game.clearing.randomElement()!
            let node = SKSpriteNode(texture: sparkle, size: CGSize(width: 6, height: 6))
            node.color = sandColors[SandGame.color(of: game.grains[i])]
            node.colorBlendFactor = 1
            node.position = point(x: i % SandGame.width, y: i / SandGame.width)
            effectLayer.addChild(node)
            let fly = SKAction.moveBy(x: .random(in: -50...50), y: .random(in: 30...120), duration: 0.8)
            fly.timingMode = .easeOut
            node.run(.sequence([.wait(forDuration: .random(in: 0...0.3)),
                                .group([fly, .fadeOut(withDuration: 0.8), .scale(to: 0.2, duration: 0.8)]), .removeFromParent()]))
        }
    }

    // MARK: Drawing

    /// Four palette colors that are easy to tell apart.
    private var sandColors: [UIColor] { [0, 2, 3, 5].map { theme.pieceColors[$0] } }

    private func point(x: Int, y: Int) -> CGPoint {
        let g = field.width / CGFloat(SandGame.width)
        return CGPoint(x: field.minX + (CGFloat(x) + 0.5) * g, y: field.maxY - (CGFloat(y) + 0.5) * g)
    }

    override func buildField() {
        boardLayer.removeAllChildren()
        let back = SKShapeNode(rect: field.insetBy(dx: -5, dy: -5), cornerRadius: 12)
        back.fillColor = theme.boardBackground
        back.strokeColor = .clear
        back.zPosition = -1
        boardLayer.addChild(back)
        let inside = SKSpriteNode(color: theme.emptyCell.mixed(with: theme.boardBackground, amount: 0.5), size: field.size)
        inside.position = CGPoint(x: field.midX, y: field.midY)
        boardLayer.addChild(inside)

        if sand.parent == nil { pieceLayer.addChild(sand) }
        sand.size = field.size
        sand.position = CGPoint(x: field.midX, y: field.midY)

        for (c, color) in sandColors.enumerated() {
            for shade in 0..<SandGame.shadeCount {
                let tint = [color, color.mixed(with: .white, amount: 0.16), color.mixed(with: .black, amount: 0.09),
                            color.mixed(with: .white, amount: 0.06)][shade]
                palette[1 + c * SandGame.shadeCount + shade] = Self.pack(tint)
            }
        }
        draw()
        refreshSides()
    }

    /// Opaque RGBA bytes, as the texture expects them.
    private static func pack(_ color: UIColor) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: nil)
        func byte(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(1, v)) * 255) }
        return byte(r) | byte(g) << 8 | byte(b) << 16 | 0xFF << 24
    }

    private func draw() {
        let w = SandGame.width, h = SandGame.height, n = SandGame.grainsPerSquare
        // The texture's first row is its bottom one.
        for y in 0..<h {
            let from = y * w, to = (h - 1 - y) * w
            for x in 0..<w { pixels[to + x] = palette[Int(game.grains[from + x])] }
        }
        if !game.clearing.isEmpty {
            // Blink between white and the sand's color, or hold steady with Reduce Motion on.
            let white = UIAccessibility.isReduceMotionEnabled || Int(game.flashClock / 0.09) % 2 == 0
            if white {
                for i in game.clearing { pixels[(h - 1 - i / w) * w + i % w] = 0xFFFF_FFFF }
            }
        }
        if !game.isOver {
            let base = 1 + game.current.color * SandGame.shadeCount
            for (sx, sy) in game.current.squares {
                for gy in 0..<n where sy + gy >= 0 {
                    for gx in 0..<n {
                        // A darker rim, so the piece still reads as four squares.
                        let edge = gx == 0 || gy == 0 || gx == n - 1 || gy == n - 1
                        pixels[(h - 1 - sy - gy) * w + sx + gx] = palette[base + (edge ? 2 : (gx &* 3 &+ gy &* 5) % 7 == 0 ? 1 : 0)]
                    }
                }
            }
        }
        let texture = pixels.withUnsafeBytes { SKTexture(data: Data($0), size: CGSize(width: w, height: h)) }
        texture.filteringMode = .nearest
        sand.texture = texture
    }

    private func refreshSides() {
        sideLayer.removeAllChildren()
        let r = headerRect
        sideLayer.addChild(sideLabel("NEXT", at: CGPoint(x: r.maxX - 26, y: r.maxY - 7)))
        sideLayer.addChild(previewNode(game.next.shape, color: sandColors[game.next.color], cell: 13,
                                       at: CGPoint(x: r.maxX - 28, y: r.minY + 22)))
    }
}
