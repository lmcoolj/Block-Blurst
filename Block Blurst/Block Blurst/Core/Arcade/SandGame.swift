//
//  SandGame.swift
//  Block Blurst
//
//  The rules of Sand Blurst: pieces fall into a box and crumble into grains of sand that
//  pile up and slide. When one color forms an unbroken path from the left wall to the right
//  wall, all the sand in that path clears. The game ends when a new piece has no room.
//

import Foundation

nonisolated struct SandGame: Codable, Sendable {
    /// Grains along one side of a piece's square.
    static let grainsPerSquare = 8
    static let width = 10 * grainsPerSquare
    static let height = 18 * grainsPerSquare
    static let colorCount = 4
    /// Slightly different tints of each color, so the sand looks grainy.
    static let shadeCount = 4
    static let clearsPerLevel = 4
    /// How long connected sand flashes before it goes.
    static let flashTime = 0.45

    struct Piece: Codable, Equatable, Sendable {
        var shape: FallingShape
        var color: Int
        var turns = 0
        /// Top-left corner of the shape's box, in grains.
        var x: Int
        var y: Int

        /// Top-left grain of each of the four squares.
        var squares: [(x: Int, y: Int)] {
            shape.cells(turns: turns).map { (x + $0.col * SandGame.grainsPerSquare, y + $0.row * SandGame.grainsPerSquare) }
        }
    }

    enum Event: Equatable, Sendable {
        case landed
        /// A path connected and is now flashing.
        case connected(grains: Int, points: Int, leveledUp: Bool)
        /// The flashing sand is gone.
        case cleared
    }

    /// 0 = empty, otherwise 1 + color × shadeCount + shade. Row by row from the top.
    private(set) var grains = [UInt8](repeating: 0, count: width * height)
    /// Grains in the path that is flashing right now.
    private(set) var clearing: [Int] = []
    private(set) var current: Piece
    private(set) var next: Piece
    private(set) var score = 0
    private(set) var clears = 0
    private(set) var piecesPlaced = 0
    private(set) var isOver = false

    private var rng: SeededRNG
    private var shapeBag: [FallingShape] = []
    private var colorBag: [Int] = []
    private var fallClock = 0.0
    private var sandClock = 0.0
    private var checkClock = 0.0
    private(set) var flashClock = 0.0
    private var tick: UInt32 = 0
    /// Sand has moved since the last search for a path.
    private var needsCheck = false

    init(seed: UInt64) {
        rng = SeededRNG(seed: seed)
        current = Piece(shape: .bar, color: 0, x: 0, y: 0)
        next = current
        current = dealPiece()
        next = dealPiece()
    }

    #if DEBUG
    /// A prepared box for tests and debug launches: each character is one square of sand
    /// ("0"-"3" = color, "." = empty), resting on the floor.
    init(seed: UInt64, floorRows: [String], first: FallingShape, color: Int) {
        self.init(seed: seed)
        let n = Self.grainsPerSquare
        for (i, line) in floorRows.enumerated() {
            for (c, ch) in line.enumerated() {
                guard let color = ch.wholeNumberValue else { continue }
                pour(x: c * n, y: Self.height - (floorRows.count - i) * n, color: color)
            }
        }
        current = Self.placed(first, color: color)
        needsCheck = true
    }
    #endif

    var level: Int { 1 + clears / Self.clearsPerLevel }

    /// Grains per second.
    static func fallSpeed(level: Int) -> Double { min(120, 26 + 5 * Double(level - 1)) }

    /// Grains per second while pulling down: about 6 squares a second, and always quicker than falling.
    static func pullSpeed(level: Int) -> Double { max(50, 1.4 * fallSpeed(level: level)) }

    static func color(of grain: UInt8) -> Int { (Int(grain) - 1) / shadeCount }

    // MARK: Player moves

    /// Slides sideways one grain at a time, stopping at walls and sand. Returns the grains moved.
    @discardableResult mutating func move(by dx: Int) -> Int {
        guard !isOver, clearing.isEmpty else { return 0 }
        var moved = 0
        while moved < abs(dx) {
            var p = current
            p.x += dx.signum()
            guard fits(p) else { break }
            current = p
            moved += 1
        }
        return moved
    }

    @discardableResult mutating func turn(clockwise: Bool = true) -> Bool {
        guard !isOver, clearing.isEmpty else { return false }
        var turned = current
        turned.turns = (current.turns + (clockwise ? 1 : 3)) & 3
        for dy in [0, -Self.grainsPerSquare] {
            for dx in [0, -4, 4, -8, 8, -12, 12, -16, 16] {
                var p = turned
                p.x += dx
                p.y += dy
                if fits(p) { current = p; return true }
            }
        }
        return false
    }

    /// Drops the piece straight down, where it crumbles.
    mutating func hardDrop() -> Event? {
        guard !isOver, clearing.isEmpty else { return nil }
        while stepDown() { score += 1 }
        return land()
    }

    /// Moves time on and returns what happened, in order.
    mutating func advance(_ dt: Double, fast: Bool) -> [Event] {
        guard !isOver else { return [] }
        if !clearing.isEmpty {
            // Everything holds its breath while the path flashes.
            flashClock += dt
            guard flashClock >= Self.flashTime else { return [] }
            for i in clearing { grains[i] = 0 }
            clearing = []
            needsCheck = true
            return [.cleared]
        }

        sandClock += dt
        while sandClock >= 1.0 / 120 {
            sandClock -= 1.0 / 120
            if settleOnce() { needsCheck = true }
        }

        var events: [Event] = []
        fallClock += dt * (fast ? Self.pullSpeed(level: level) : Self.fallSpeed(level: level))
        while fallClock >= 1 {
            fallClock -= 1
            if stepDown() {
                if fast { score += 1 }
            } else {
                events.append(land())
                break
            }
        }

        checkClock += dt
        if needsCheck, checkClock >= 0.08 {
            checkClock = 0
            needsCheck = false
            let path = connectedSand()
            if !path.isEmpty {
                let levelBefore = level
                let points = path.count * levelBefore
                clearing = path
                flashClock = 0
                score += points
                clears += 1
                events.append(.connected(grains: path.count, points: points, leveledUp: level > levelBefore))
            }
        }
        return events
    }

    // MARK: Sand

    /// Every grain falls one step, or slides diagonally if it's blocked. Returns whether any moved.
    private mutating func settleOnce() -> Bool {
        tick &+= 1
        let w = Self.width, h = Self.height, tick = tick
        return grains.withUnsafeMutableBufferPointer { g in
            var moved = false
            for y in stride(from: h - 2, through: 0, by: -1) {
                let row = y * w
                let leftToRight = (tick &+ UInt32(y)) & 1 == 0
                for k in 0..<w {
                    let x = leftToRight ? k : w - 1 - k
                    let i = row + x, v = g[i]
                    guard v != 0 else { continue }
                    let below = i + w
                    if g[below] == 0 {
                        g[below] = v; g[i] = 0; moved = true
                        continue
                    }
                    // Alternate the preferred side so piles stay even.
                    let first = (tick &+ UInt32(x)) & 1 == 0 ? -1 : 1
                    for attempt in 0..<2 {
                        let side = attempt == 0 ? first : -first
                        let nx = x + side
                        if nx >= 0, nx < w, g[below + side] == 0, g[i + side] == 0 {
                            g[below + side] = v; g[i] = 0; moved = true
                            break
                        }
                    }
                }
            }
            return moved
        }
    }

    /// Grains of one color joined (sides or corners) all the way from the left wall to the right.
    private func connectedSand() -> [Int] {
        let w = Self.width, h = Self.height
        var seen = [Bool](repeating: false, count: grains.count)
        var result: [Int] = []
        for startRow in 0..<h {
            let start = startRow * w
            guard grains[start] != 0, !seen[start] else { continue }
            let color = Self.color(of: grains[start])
            var group = [start], next = 0, reachesRight = false
            seen[start] = true
            while next < group.count {
                let i = group[next]; next += 1
                let x = i % w, y = i / w
                if x == w - 1 { reachesRight = true }
                for ny in max(0, y - 1)...min(h - 1, y + 1) {
                    for nx in max(0, x - 1)...min(w - 1, x + 1) {
                        let j = ny * w + nx
                        if !seen[j], grains[j] != 0, Self.color(of: grains[j]) == color {
                            seen[j] = true
                            group.append(j)
                        }
                    }
                }
            }
            if reachesRight { result += group }
        }
        return result
    }

    // MARK: Pieces

    private func fits(_ piece: Piece) -> Bool {
        let n = Self.grainsPerSquare, w = Self.width
        for (sx, sy) in piece.squares {
            guard sx >= 0, sx + n <= w, sy + n <= Self.height else { return false }
            for y in max(0, sy)..<max(0, sy + n) {
                for x in sx..<(sx + n) where grains[y * w + x] != 0 { return false }
            }
        }
        return true
    }

    private mutating func stepDown() -> Bool {
        var p = current
        p.y += 1
        guard fits(p) else { return false }
        current = p
        return true
    }

    private mutating func land() -> Event {
        for (x, y) in current.squares { pour(x: x, y: y, color: current.color) }
        piecesPlaced += 1
        needsCheck = true
        fallClock = 0
        current = next
        next = dealPiece()
        if !fits(current) { isOver = true }
        return .landed
    }

    /// Fills one square with sand, leaving grains that are already there.
    private mutating func pour(x: Int, y: Int, color: Int) {
        let n = Self.grainsPerSquare
        for gy in max(0, y)..<max(0, y + n) {
            for gx in x..<(x + n) where grains[gy * Self.width + gx] == 0 {
                grains[gy * Self.width + gx] = UInt8(1 + color * Self.shadeCount + rng.int(below: Self.shadeCount))
            }
        }
    }

    private static func placed(_ shape: FallingShape, color: Int) -> Piece {
        let top = shape.cells(turns: 0).map(\.row).min() ?? 0
        return Piece(shape: shape, color: color,
                     x: (width - shape.boxSize * grainsPerSquare) / 2, y: -top * grainsPerSquare)
    }

    /// Shapes and colors each come from a shuffled bag, so nothing stays away for long.
    private mutating func dealPiece() -> Piece {
        if shapeBag.isEmpty { shapeBag = FallingShape.allCases; rng.shuffle(&shapeBag) }
        if colorBag.isEmpty { colorBag = Array(0..<Self.colorCount); rng.shuffle(&colorBag) }
        return Self.placed(shapeBag.removeLast(), color: colorBag.removeLast())
    }
}
