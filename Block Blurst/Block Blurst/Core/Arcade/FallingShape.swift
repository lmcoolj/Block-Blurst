//
//  FallingShape.swift
//  Block Blurst
//
//  The seven ways to join four squares, used by Block Drop and Sand Blurst.
//  Each is drawn inside a square box and turns around the box's center.
//

import Foundation

nonisolated enum FallingShape: Int, CaseIterable, Codable, Sendable {
    case bar, square, tee, rightStep, leftStep, leftHook, rightHook

    private var pattern: [String] {
        switch self {
        case .bar: ["....", "####", "....", "...."]
        case .square: ["##", "##"]
        case .tee: [".#.", "###", "..."]
        case .rightStep: [".##", "##.", "..."]
        case .leftStep: ["##.", ".##", "..."]
        case .leftHook: ["#..", "###", "..."]
        case .rightHook: ["..#", "###", "..."]
        }
    }

    /// Side of the box the shape turns in.
    var boxSize: Int { pattern.count }

    /// Squares after `turns` clockwise quarter turns, precomputed.
    func cells(turns: Int) -> [Cell] { Self.table[rawValue][turns & 3] }

    private static let table: [[[Cell]]] = allCases.map { shape in
        let n = shape.boxSize
        var cells: [Cell] = []
        for (r, line) in shape.pattern.enumerated() {
            for (c, ch) in line.enumerated() where ch == "#" { cells.append(Cell(row: r, col: c)) }
        }
        return (0..<4).map { turns in
            var turned = cells
            for _ in 0..<turns { turned = turned.map { Cell(row: $0.col, col: n - 1 - $0.row) } }
            return turned
        }
    }
}
