//
//  TraySolver.swift
//  Block Blurst
//
//  Answers: "can all of these pieces be placed on this board, in some order?"
//  It tries every order and every position, and clears full lines between
//  placements exactly as the real game does. Failed (board, pieces-left)
//  states are remembered so the search never repeats work.
//

import Foundation

nonisolated enum TraySolver {
    /// One move of a solution: put `shapes[shapeIndex]` at `origin`.
    struct Step: Hashable, Sendable {
        let shapeIndex: Int
        let origin: Cell
    }

    static func isSolvable(board: UInt64, shapes: [Shape]) -> Bool {
        solve(board: board, shapes: shapes) != nil
    }

    /// A placement order that uses every shape, or nil if none exists.
    static func solve(board: UInt64, shapes: [Shape]) -> [Step]? {
        precondition(shapes.count <= 8, "Solver supports at most 8 pieces")
        var search = Search(shapes: shapes)
        var path: [Step] = []
        let all = UInt8((1 << shapes.count) - 1)
        return search.run(board: board, remaining: all, path: &path) ? path : nil
    }

    private struct Key: Hashable {
        let board: UInt64
        let remaining: UInt8
    }

    private struct Search {
        let shapes: [Shape]
        var failed: Set<Key> = []

        mutating func run(board: UInt64, remaining: UInt8, path: inout [Step]) -> Bool {
            if remaining == 0 { return true }
            let key = Key(board: board, remaining: remaining)
            if failed.contains(key) { return false }

            var tried: [UInt64] = []   // identical pieces only need to be tried once per level
            for i in shapes.indices where remaining & (1 << i) != 0 {
                let shape = shapes[i]
                if tried.contains(shape.baseMask) { continue }
                tried.append(shape.baseMask)

                let rest = remaining & ~(1 << i)
                for position in shape.positions where position.mask & board == 0 {
                    if rest == 0 {
                        path.append(Step(shapeIndex: i, origin: position.origin))
                        return true
                    }
                    let next = Bitboard.resolve(board | position.mask)
                    path.append(Step(shapeIndex: i, origin: position.origin))
                    if run(board: next, remaining: rest, path: &path) { return true }
                    path.removeLast()
                }
            }
            failed.insert(key)
            return false
        }
    }
}
