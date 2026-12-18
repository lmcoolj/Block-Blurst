//
//  PieceCatalog.swift
//  Block Blurst
//
//  The fixed set of pieces and their draw weights. These weights are the only
//  thing that shapes the random draw; nothing adapts to the player's score,
//  board or history. Total weight is 55, so a weight of 1 is a ~1.8% chance
//  per draw (before the solvability filter).
//
//  Color groups (index into the palette):
//    0 small   – single block, 2-long lines
//    1 lines   – 3, 4 and 5-long lines
//    2 blocks  – 2×2 and 3×3 squares, 2×3 rectangles
//    3 corners – 3-cell and 5-cell corners
//    4 hooks   – 4-cell L / J shapes
//    5 twists  – T and S / Z shapes
//

import Foundation

nonisolated enum PieceCatalog {
    static let colorCount = 6

    static let all: [Shape] = [
        // Small (color 0)
        Shape(id: "dot", pattern: ["#"], weight: 3, colorIndex: 0),
        Shape(id: "line2-h", pattern: ["##"], weight: 3, colorIndex: 0),
        Shape(id: "line2-v", pattern: ["#", "#"], weight: 3, colorIndex: 0),

        // Lines (color 1)
        Shape(id: "line3-h", pattern: ["###"], weight: 3, colorIndex: 1),
        Shape(id: "line3-v", pattern: ["#", "#", "#"], weight: 3, colorIndex: 1),
        Shape(id: "line4-h", pattern: ["####"], weight: 2, colorIndex: 1),
        Shape(id: "line4-v", pattern: ["#", "#", "#", "#"], weight: 2, colorIndex: 1),
        Shape(id: "line5-h", pattern: ["#####"], weight: 1, colorIndex: 1),
        Shape(id: "line5-v", pattern: ["#", "#", "#", "#", "#"], weight: 1, colorIndex: 1),

        // Blocks (color 2)
        Shape(id: "square2", pattern: ["##", "##"], weight: 3, colorIndex: 2),
        Shape(id: "square3", pattern: ["###", "###", "###"], weight: 1, colorIndex: 2),
        Shape(id: "rect-wide", pattern: ["###", "###"], weight: 1, colorIndex: 2),
        Shape(id: "rect-tall", pattern: ["##", "##", "##"], weight: 1, colorIndex: 2),

        // Small corners (color 3)
        Shape(id: "corner3-a", pattern: ["#.", "##"], weight: 2, colorIndex: 3),
        Shape(id: "corner3-b", pattern: [".#", "##"], weight: 2, colorIndex: 3),
        Shape(id: "corner3-c", pattern: ["##", "#."], weight: 2, colorIndex: 3),
        Shape(id: "corner3-d", pattern: ["##", ".#"], weight: 2, colorIndex: 3),

        // Big corners (color 3)
        Shape(id: "corner5-a", pattern: ["#..", "#..", "###"], weight: 1, colorIndex: 3),
        Shape(id: "corner5-b", pattern: ["..#", "..#", "###"], weight: 1, colorIndex: 3),
        Shape(id: "corner5-c", pattern: ["###", "#..", "#.."], weight: 1, colorIndex: 3),
        Shape(id: "corner5-d", pattern: ["###", "..#", "..#"], weight: 1, colorIndex: 3),

        // Hooks: L and J in every fixed orientation (color 4)
        Shape(id: "hook-a", pattern: ["#.", "#.", "##"], weight: 1, colorIndex: 4),
        Shape(id: "hook-b", pattern: [".#", ".#", "##"], weight: 1, colorIndex: 4),
        Shape(id: "hook-c", pattern: ["##", "#.", "#."], weight: 1, colorIndex: 4),
        Shape(id: "hook-d", pattern: ["##", ".#", ".#"], weight: 1, colorIndex: 4),
        Shape(id: "hook-e", pattern: ["###", "#.."], weight: 1, colorIndex: 4),
        Shape(id: "hook-f", pattern: ["###", "..#"], weight: 1, colorIndex: 4),
        Shape(id: "hook-g", pattern: ["#..", "###"], weight: 1, colorIndex: 4),
        Shape(id: "hook-h", pattern: ["..#", "###"], weight: 1, colorIndex: 4),

        // T shapes (color 5)
        Shape(id: "tee-down", pattern: ["###", ".#."], weight: 1, colorIndex: 5),
        Shape(id: "tee-up", pattern: [".#.", "###"], weight: 1, colorIndex: 5),
        Shape(id: "tee-right", pattern: ["#.", "##", "#."], weight: 1, colorIndex: 5),
        Shape(id: "tee-left", pattern: [".#", "##", ".#"], weight: 1, colorIndex: 5),

        // S / Z shapes (color 5)
        Shape(id: "zig-h", pattern: ["##.", ".##"], weight: 1, colorIndex: 5),
        Shape(id: "zag-h", pattern: [".##", "##."], weight: 1, colorIndex: 5),
        Shape(id: "zig-v", pattern: [".#", "##", "#."], weight: 1, colorIndex: 5),
        Shape(id: "zag-v", pattern: ["#.", "##", ".#"], weight: 1, colorIndex: 5),
    ]

    static let byID: [String: Shape] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func shape(id: String) -> Shape? { byID[id] }

    static var totalWeight: Int { all.reduce(0) { $0 + $1.weight } }

    /// The most lines one piece can complete at once: a piece spanning r rows and c columns
    /// can finish at most r + c lines. With this catalog that is 6 (for example the 3×3 square
    /// completing 3 rows and 3 columns).
    static let maxLinesInOneMove = all.map { $0.width + $0.height }.max() ?? 0
}
