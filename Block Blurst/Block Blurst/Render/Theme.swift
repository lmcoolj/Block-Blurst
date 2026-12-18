//
//  Theme.swift
//  Block Blurst
//
//  All colors used to draw the game: palette "Dusk", a cool slate with clear
//  jewel-tone pieces, in a light and a dark version that follow the system
//  appearance.
//

import UIKit

struct Theme {
    var background: UIColor
    var boardBackground: UIColor
    var emptyCell: UIColor
    /// Surface for cards (game over, settings).
    var card: UIColor
    var primaryText: UIColor
    var secondaryText: UIColor
    /// Used for highlights such as "New best score".
    var accent: UIColor
    /// One color per piece color group (see `PieceCatalog`):
    /// small, lines, blocks, corners, hooks, twists.
    var pieceColors: [UIColor]

    func color(forGroup index: Int) -> UIColor {
        pieceColors[index % pieceColors.count]
    }

    static let duskLight = Theme(
        background: UIColor(hex: 0xF1F1F6),
        boardBackground: UIColor(hex: 0xE1E2EC),
        emptyCell: UIColor(hex: 0xCFD1DF),
        card: UIColor(hex: 0xFFFFFF),
        primaryText: UIColor(hex: 0x22243A),
        secondaryText: UIColor(hex: 0x6E7190),
        accent: UIColor(hex: 0x5B6CFF),
        pieceColors: [0x2EC4B6, 0x4CB5F5, 0xFFB347, 0xFF7A90, 0x9B5DE5, 0x5B6CFF].map { UIColor(hex: $0) }
    )

    static let duskDark = Theme(
        background: UIColor(hex: 0x13141F),
        boardBackground: UIColor(hex: 0x1C1E2D),
        emptyCell: UIColor(hex: 0x262839),
        card: UIColor(hex: 0x1F2132),
        primaryText: UIColor(hex: 0xECEDF7),
        secondaryText: UIColor(hex: 0x8285A3),
        accent: UIColor(hex: 0x7382FF),
        pieceColors: [0x3FD6C8, 0x64C3F8, 0xFFC066, 0xFF8FA2, 0xAE79EE, 0x7382FF].map { UIColor(hex: $0) }
    )

    /// The theme for a light or dark appearance.
    static func forStyle(_ style: UIUserInterfaceStyle) -> Theme {
        style == .dark ? duskDark : duskLight
    }

    /// The theme in use. Updated by `GameViewController` when the appearance changes.
    static var current = Theme.duskLight
}

extension UIColor {
    /// Linear blend toward `other` (0 = self, 1 = other).
    func mixed(with other: UIColor, amount: CGFloat) -> UIColor {
        guard amount > 0 else { return self }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = min(1, amount)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t,
                       blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }

    /// True for dark backgrounds (used to pick rainbow brightness).
    var isDark: Bool {
        var white: CGFloat = 0
        getWhite(&white, alpha: nil)
        return white < 0.5
    }

    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}
