//
//  Theme.swift
//  Block Blurst
//
//  All colors and sizes used to draw the game. Phase 3 uses neutral
//  placeholder colors; the chosen palette replaces them in Phase 4.
//

import UIKit

struct Theme {
    var background: UIColor
    var boardBackground: UIColor
    var emptyCell: UIColor
    var primaryText: UIColor
    var secondaryText: UIColor
    /// One color per piece color group (see `PieceCatalog`).
    var pieceColors: [UIColor]

    func color(forGroup index: Int) -> UIColor {
        pieceColors[index % pieceColors.count]
    }

    static let placeholderLight = Theme(
        background: UIColor(hex: 0xF2F2F2),
        boardBackground: UIColor(hex: 0xDADADA),
        emptyCell: UIColor(hex: 0xC8C8C8),
        primaryText: UIColor(hex: 0x222222),
        secondaryText: UIColor(hex: 0x777777),
        pieceColors: [0x4A90D9, 0x50B36B, 0xE0A040, 0xD9534F, 0x8E6CC9, 0x3FB5B0].map { UIColor(hex: $0) }
    )

    static let placeholderDark = Theme(
        background: UIColor(hex: 0x161618),
        boardBackground: UIColor(hex: 0x232326),
        emptyCell: UIColor(hex: 0x2E2E32),
        primaryText: UIColor(hex: 0xF2F2F2),
        secondaryText: UIColor(hex: 0x8E8E93),
        pieceColors: [0x5A9EE6, 0x5CC27A, 0xEBAE52, 0xE86560, 0xA07FDB, 0x4CC4BF].map { UIColor(hex: $0) }
    )

    /// The theme for a light or dark appearance.
    static func forStyle(_ style: UIUserInterfaceStyle) -> Theme {
        style == .dark ? placeholderDark : placeholderLight
    }

    /// The theme in use. Updated by `GameViewController` when the appearance changes.
    static var current = Theme.placeholderLight
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}
