//
//  BlockSkin.swift
//  Block Blurst
//
//  Special looks for blocks, unlocked by clearing the whole board. Each clean board in
//  a game moves to the next skin: Watermelon, then Lava, then Magma, then back to the
//  plain colors. All artwork is drawn here with Core Graphics.
//

import SpriteKit

enum BlockSkin: Int, CaseIterable {
    case classic, watermelon, lava, magma

    /// The skin for a game that has emptied the board `cleanBoards` times.
    init(cleanBoards: Int) {
        self = BlockSkin.allCases[max(0, cleanBoards) % BlockSkin.allCases.count]
    }

    /// What blocks look like right now (set by the game scene).
    static var current: BlockSkin = .classic

    /// Node name marking a sprite drawn with a skin (see `applyTint`).
    static let skinnedNodeName = "skinned"

    /// Shown when the skin changes.
    var announcement: String {
        switch self {
        case .classic: "Back to basics"
        case .watermelon: "Watermelon blocks!"
        case .lava: "Lava blocks!"
        case .magma: "Magma blocks!"
        }
    }

    /// Color for burst shards, floating points and similar, matching the skin.
    var accentColor: UIColor? {
        switch self {
        case .classic: nil
        case .watermelon: UIColor(hex: 0xF2545B)
        case .lava: UIColor(hex: 0xFF8A00)
        case .magma: UIColor(hex: 0xFF5A1F)
        }
    }

    /// Different seed and crack layouts so a board of skinned blocks doesn't look stamped.
    static let variants = 3

    // MARK: Textures

    private static var cache: [String: SKTexture] = [:]

    /// The block's main texture.
    func texture(side: CGFloat, scale: CGFloat, variant: Int) -> SKTexture {
        cached("base", side, scale, variant) { rect, ctx in draw(in: rect, ctx: ctx, variant: variant) }
    }

    /// An additive glow layered on top and pulsed (lava and magma only).
    func glowTexture(side: CGFloat, scale: CGFloat, variant: Int) -> SKTexture? {
        switch self {
        case .classic, .watermelon: return nil
        case .lava:
            return cached("glow", side, scale, variant) { rect, ctx in
                let colors = [UIColor(hex: 0xFFF3B0, alpha: 0.95).cgColor, UIColor(hex: 0xFFB000, alpha: 0).cgColor]
                let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])!
                let c = CGPoint(x: rect.midX + CGFloat(variant - 1) * rect.width * 0.08, y: rect.midY)
                ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c,
                                       endRadius: rect.width * 0.42, options: [])
            }
        case .magma:
            return cached("glow", side, scale, variant) { rect, ctx in
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.setShadow(offset: .zero, blur: rect.width * 0.12, color: UIColor(hex: 0xFF6A00).cgColor)
                ctx.setStrokeColor(UIColor(hex: 0xFFD166).cgColor)
                ctx.setLineWidth(rect.width * 0.05)
                ctx.addPath(Self.crackPath(in: rect, variant: variant))
                ctx.strokePath()
            }
        }
    }

    private func cached(_ layer: String, _ side: CGFloat, _ scale: CGFloat, _ variant: Int,
                        draw: (CGRect, CGContext) -> Void) -> SKTexture {
        let key = "\(rawValue)-\(layer)-\(Int((side * scale).rounded()))-\(variant)"
        if let t = Self.cache[key] { return t }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let rect = CGRect(origin: .zero, size: size)
            let ctx = context.cgContext
            ctx.addPath(UIBezierPath(roundedRect: rect, cornerRadius: side * 0.18).cgPath)
            ctx.clip()
            draw(rect, ctx)
        }
        let texture = SKTexture(image: image)
        Self.cache[key] = texture
        return texture
    }

    private func draw(in rect: CGRect, ctx: CGContext, variant: Int) {
        let s = rect.width
        switch self {
        case .classic:
            UIColor.white.setFill()
            ctx.fill(rect)

        case .watermelon:
            // Dark rind, pale inner rind, then juicy red flesh with seeds.
            UIColor(hex: 0x1F7A3A).setFill()
            ctx.fill(rect)
            UIColor(hex: 0x43A047).setFill()
            for i in 0..<4 {   // stripes on the rind
                let x = s * (0.12 + 0.24 * CGFloat(i))
                UIBezierPath(rect: CGRect(x: x, y: 0, width: s * 0.08, height: s)).fill()
            }
            UIColor(hex: 0xD7F5C8).setFill()
            UIBezierPath(roundedRect: rect.insetBy(dx: s * 0.09, dy: s * 0.09), cornerRadius: s * 0.13).fill()
            let flesh = rect.insetBy(dx: s * 0.15, dy: s * 0.15)
            let colors = [UIColor(hex: 0xFF7A85).cgColor, UIColor(hex: 0xE63946).cgColor]
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])!
            ctx.saveGState()
            ctx.addPath(UIBezierPath(roundedRect: flesh, cornerRadius: s * 0.09).cgPath)
            ctx.clip()
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: flesh.midX, y: flesh.midY), startRadius: 0,
                                   endCenter: CGPoint(x: flesh.midX, y: flesh.midY), endRadius: flesh.width * 0.75,
                                   options: [.drawsAfterEndLocation])
            ctx.restoreGState()
            let seedSets: [[(CGFloat, CGFloat, CGFloat)]] = [
                [(0.35, 0.38, -20), (0.62, 0.45, 15), (0.45, 0.66, -5)],
                [(0.40, 0.33, 10), (0.30, 0.60, -25), (0.64, 0.62, 20)],
                [(0.50, 0.40, 0), (0.33, 0.55, -30), (0.66, 0.58, 25)],
            ]
            UIColor(hex: 0x1B1B1B).setFill()
            for (x, y, angle) in seedSets[variant % seedSets.count] {
                ctx.saveGState()
                ctx.translateBy(x: s * x, y: s * y)
                ctx.rotate(by: angle * .pi / 180)
                UIBezierPath(ovalIn: CGRect(x: -s * 0.035, y: -s * 0.055, width: s * 0.07, height: s * 0.11)).fill()
                ctx.restoreGState()
            }
            UIColor(white: 1, alpha: 0.18).setFill()
            UIBezierPath(ovalIn: CGRect(x: s * 0.2, y: s * 0.18, width: s * 0.3, height: s * 0.14)).fill()

        case .lava:
            // Molten: hot orange-yellow core fading to deep red, with cooling dark crust.
            let colors = [UIColor(hex: 0xFFC233).cgColor, UIColor(hex: 0xFF6A00).cgColor, UIColor(hex: 0xB3141F).cgColor]
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 0.55, 1])!
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: s * 0.72,
                                   options: [.drawsAfterEndLocation])
            let crusts: [[CGRect]] = [
                [CGRect(x: 0.05, y: 0.62, width: 0.34, height: 0.24), CGRect(x: 0.6, y: 0.08, width: 0.3, height: 0.2)],
                [CGRect(x: 0.58, y: 0.6, width: 0.34, height: 0.28), CGRect(x: 0.08, y: 0.12, width: 0.26, height: 0.18)],
                [CGRect(x: 0.3, y: 0.72, width: 0.4, height: 0.2), CGRect(x: 0.04, y: 0.3, width: 0.18, height: 0.3)],
            ]
            UIColor(hex: 0x3A0A05, alpha: 0.7).setFill()
            for r in crusts[variant % crusts.count] {
                UIBezierPath(ovalIn: CGRect(x: r.minX * s, y: r.minY * s, width: r.width * s, height: r.height * s)).fill()
            }

        case .magma:
            // Dark volcanic rock; the glowing cracks live in the glow layer.
            let colors = [UIColor(hex: 0x4A2C24).cgColor, UIColor(hex: 0x1E1210).cgColor]
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: s, y: s), options: [])
            ctx.setStrokeColor(UIColor(hex: 0x8C1C13).cgColor)
            ctx.setLineWidth(s * 0.11)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.addPath(Self.crackPath(in: rect, variant: variant))
            ctx.strokePath()
        }
    }

    /// Jagged crack lines through a block (magma).
    private static func crackPath(in rect: CGRect, variant: Int) -> CGPath {
        let s = rect.width
        let sets: [[[CGPoint]]] = [
            [[.init(x: 0.0, y: 0.3), .init(x: 0.3, y: 0.42), .init(x: 0.45, y: 0.35), .init(x: 0.7, y: 0.6), .init(x: 1.0, y: 0.55)],
             [.init(x: 0.45, y: 0.35), .init(x: 0.5, y: 0.0)]],
            [[.init(x: 0.2, y: 0.0), .init(x: 0.35, y: 0.3), .init(x: 0.3, y: 0.55), .init(x: 0.55, y: 0.75), .init(x: 0.6, y: 1.0)],
             [.init(x: 0.3, y: 0.55), .init(x: 0.0, y: 0.7)], [.init(x: 0.55, y: 0.75), .init(x: 1.0, y: 0.8)]],
            [[.init(x: 0.0, y: 0.75), .init(x: 0.25, y: 0.6), .init(x: 0.5, y: 0.65), .init(x: 0.62, y: 0.38), .init(x: 1.0, y: 0.25)],
             [.init(x: 0.62, y: 0.38), .init(x: 0.7, y: 0.0)]],
        ]
        let path = CGMutablePath()
        for line in sets[variant % sets.count] {
            path.addLines(between: line.map { CGPoint(x: $0.x * s, y: $0.y * s) })
        }
        return path
    }
}
