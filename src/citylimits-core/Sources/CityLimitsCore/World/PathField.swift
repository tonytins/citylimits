/// One of the eight ways from a tile to the next, numbered 1 to 8 from north, clockwise, as
/// Micropolis' directions are.
public enum Way: Int, CaseIterable, Hashable, Sendable {
    case north = 1, northEast, east, southEast, south, southWest, west, northWest

    public var dx: Int {
        switch self {
        case .north, .south: 0
        case .northEast, .east, .southEast: 1
        case .southWest, .west, .northWest: -1
        }
    }

    public var dy: Int {
        switch self {
        case .east, .west: 0
        case .southEast, .south, .southWest: 1
        case .northWest, .north, .northEast: -1
        }
    }

    public var isDiagonal: Bool { dx != 0 && dy != 0 }

    public var opposite: Way { Way(rawValue: (rawValue + 3) % 8 + 1) ?? self }

    /// How many eighths of a turn it is to another way, the shorter way round.
    public func turn(to other: Way) -> Int {
        let apart = abs(rawValue - other.rawValue)
        return min(apart, 8 - apart)
    }
}

/// The best ways over a grid of tiles to the nearest of some goals. It's worked out for every tile
/// at once, so anything on the map can ask it for the next step from wherever it is, and it knows
/// nothing of what's moving: whoever makes one says what each step costs. It uses no random
/// numbers, so the same grid and costs always give the same ways.
public struct PathField: Sendable {
    public let width: Int
    public let height: Int
    // What it costs to get to a goal from each tile, row by row, or -1 where none can be reached.
    private var costs: [Int]
    // The ways to set out from each tile that cost the least, a bit for each.
    private var best: [UInt8]

    /// Works out the ways to `goals`; those off the grid are passed over. `cost` says what a step
    /// from a tile one way costs, or nil where there's no going, and is only asked about steps that
    /// stay on the grid. Costs are above 0, and small, as time and memory grow with the longest way's.
    /// For something that only goes four ways, it says nil to the diagonals.
    public init(width: Int, height: Int, to goals: [(x: Int, y: Int)], cost: (_ x: Int, _ y: Int, _ way: Way) -> Int?) {
        precondition(width >= 0 && height >= 0, "a grid can't be \(width) by \(height)")
        self.width = width
        self.height = height
        costs = Array(repeating: -1, count: width * height)
        best = Array(repeating: 0, count: width * height)

        // Outwards from the goals, the nearest tiles first: each list holds the tiles found at one cost.
        var found: [[Int]] = [[]]
        for goal in goals where (0..<width).contains(goal.x) && (0..<height).contains(goal.y) && costs[goal.y * width + goal.x] != 0 {
            costs[goal.y * width + goal.x] = 0
            found[0].append(goal.y * width + goal.x)
        }
        var reached = 0
        while reached < found.count {
            for tile in found[reached] where costs[tile] == reached {
                let (x, y) = (tile % width, tile / width)
                for way in Way.allCases {
                    let (fromX, fromY) = (x - way.dx, y - way.dy)
                    guard (0..<width).contains(fromX), (0..<height).contains(fromY), let step = cost(fromX, fromY, way), step > 0 else { continue }
                    let from = fromY * width + fromX, total = reached + step
                    if costs[from] < 0 || total < costs[from] {
                        costs[from] = total
                        best[from] = Self.bit(way)
                        while found.count <= total { found.append([]) }
                        found[total].append(from)
                    } else if total == costs[from] {
                        best[from] |= Self.bit(way)
                    }
                }
            }
            found[reached] = []
            reached += 1
        }
    }

    private static func bit(_ way: Way) -> UInt8 { 1 << UInt8(way.rawValue - 1) }

    /// What it costs to get from a tile to the nearest goal: 0 on one, and nil where none can be
    /// reached or off the grid.
    public func cost(from x: Int, _ y: Int) -> Int? {
        guard (0..<width).contains(x), (0..<height).contains(y), costs[y * width + x] >= 0 else { return nil }
        return costs[y * width + x]
    }

    /// The next step from a tile, or nil on a goal and where none can be reached. Of several as good,
    /// it's the one that turns the least from `facing`, so what follows it doesn't zigzag.
    public func step(from x: Int, _ y: Int, facing: Way) -> Way? {
        guard cost(from: x, y) != nil else { return nil }
        let ways = best[y * width + x]
        return Way.allCases.filter { ways & Self.bit($0) != 0 }.min { $0.turn(to: facing) < $1.turn(to: facing) }
    }

    /// The tiles something passes over next from a tile, at most `most` of them.
    public func path(from x: Int, _ y: Int, facing: Way, most: Int) -> [(x: Int, y: Int)] {
        var (x, y, facing) = (x, y, facing)
        var tiles: [(x: Int, y: Int)] = []
        while tiles.count < most, let way = step(from: x, y, facing: facing) {
            (x, y, facing) = (x + way.dx, y + way.dy, way)
            tiles.append((x, y))
        }
        return tiles
    }
}
