//
//  BlockNodes.swift
//  Block Blurst
//
//  Sprites for single blocks and whole pieces. Every block is a sprite using one
//  shared white rounded-square texture, tinted per color: cheap to draw (one
//  texture, batched) and easy to animate.
//

import SpriteKit

enum BlockTexture {
    private static var cache: [Int: SKTexture] = [:]

    /// A white rounded square, rendered once per pixel size.
    static func texture(side: CGFloat, scale: CGFloat) -> SKTexture {
        let key = Int((side * scale).rounded())
        if let t = cache[key] { return t }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: side * 0.18).fill()
        }
        let texture = SKTexture(image: image)
        cache[key] = texture
        return texture
    }
}

/// Sizing shared by the board and pieces.
struct BlockMetrics {
    /// Distance between neighbouring cell centers.
    let cell: CGFloat
    /// Screen pixels per point, for crisp textures.
    let scale: CGFloat
    /// Drawn size of one block (a little smaller than the cell, leaving a gap).
    var block: CGFloat { (cell * 0.9).rounded() }
}

func makeBlock(color: UIColor, metrics: BlockMetrics) -> SKSpriteNode {
    let sprite = SKSpriteNode(texture: BlockTexture.texture(side: metrics.block, scale: metrics.scale),
                              size: CGSize(width: metrics.block, height: metrics.block))
    sprite.color = color
    sprite.colorBlendFactor = 1
    return sprite
}

/// A whole piece drawn around its own center, at board-cell size (scale it for the tray).
final class PieceNode: SKNode {
    let shape: Shape
    let slot: Int
    private(set) var blocks: [SKSpriteNode] = []

    init(shape: Shape, slot: Int, color: UIColor, metrics: BlockMetrics) {
        self.shape = shape
        self.slot = slot
        super.init()
        for cell in shape.cells {
            let block = makeBlock(color: color, metrics: metrics)
            block.position = PieceNode.offset(of: cell, in: shape, cell: metrics.cell)
            addChild(block)
            blocks.append(block)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Position of a block's center relative to the piece's center.
    static func offset(of cell: Cell, in shape: Shape, cell size: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(cell.col) + 0.5 - CGFloat(shape.width) / 2) * size,
                y: (CGFloat(shape.height) / 2 - CGFloat(cell.row) - 0.5) * size)
    }

    var dimmed: Bool = false {
        didSet { alpha = dimmed ? 0.35 : 1 }
    }
}
