/// Where a bridge opens for a ship. Every bridge a ship could pass has one opening, in the middle
/// of where there's open water on both sides, and it's up while a ship is near, as Micropolis'
/// drawbridges are, and no trip crosses it then. It all follows from the map and the ship, so
/// nothing about it is saved.
public struct Drawbridge: Hashable, Sendable {
    /// How near a ship brings it up, in pixels across and down together, 16 to a tile.
    public static let range = 300
    /// The road that's missing while it's up, in tiles along the bridge from the middle.
    static let gap = -1...1

    /// The middle of the opening, on the bridge's northern or western side.
    public let x: Int
    public let y: Int
    /// How many bridges stand side by side here, which open as one.
    public let depth: Int
    /// Whether the road runs across, west to east, so ships pass north and south.
    public let runsAcross: Bool

    /// Whether a tile is in the middle of the opening, where ships pass.
    func isPassage(_ x: Int, _ y: Int) -> Bool {
        runsAcross ? x == self.x && (self.y..<self.y + depth).contains(y) : y == self.y && (self.x..<self.x + depth).contains(x)
    }

    /// Whether a tile's road is missing while it's up.
    func isGap(_ x: Int, _ y: Int) -> Bool {
        Self.gap.contains { runsAcross ? isPassage(x - $0, y) : isPassage(x, y - $0) }
    }

    /// The bridges that are up for a ship.
    public static func open(for ship: Ship, on map: TileMap) -> [Drawbridge] {
        let reach = range / Vehicles.tileSize + 1
        let (shipX, shipY) = (ship.x / Vehicles.tileSize, ship.y / Vehicles.tileSize)
        var open: [Drawbridge] = []
        for y in max(0, shipY - reach)..<max(0, min(map.height, shipY + reach + 1)) {
            for x in max(0, shipX - reach)..<max(0, min(map.width, shipX + reach + 1)) where map[x, y].isBridge {
                let middle = Vehicles.centre(x, y)
                guard Vehicles.distance(ship.x, ship.y, middle.x, middle.y) < range, let bridge = Drawbridge(ofBridgeAt: x, y, on: map), (bridge.x, bridge.y) == (x, y)
                else { continue }
                open.append(bridge)
            }
        }
        return open
    }

    /// The opening of the bridge a tile is part of, or nil when there's nowhere for a ship to pass.
    init?(ofBridgeAt x: Int, _ y: Int, on map: TileMap) {
        guard map.state(atOrDefault: x, y).isBridge else { return nil }
        // Bridges side by side join each other, so the longer way is the way the road runs.
        let across = Self.run(from: x, y, (1, 0), on: map), down = Self.run(from: x, y, (0, 1), on: map)
        let runsAcross = across.count >= down.count
        let along = runsAcross ? (dx: 1, dy: 0) : (dx: 0, dy: 1), over = (dx: along.dy, dy: along.dx)
        let side = runsAcross ? down.lowerBound : across.lowerBound
        let (sideX, sideY) = (x + over.dx * side, y + over.dy * side)

        let passages = Self.run(from: sideX, sideY, along, on: map).compactMap { step -> (x: Int, y: Int, depth: Int)? in
            let (px, py) = (sideX + along.dx * step, sideY + along.dy * step)
            guard !map.state(atOrDefault: px - over.dx, py - over.dy).isBridge else { return nil }
            var depth = 0
            while map.state(atOrDefault: px + over.dx * depth, py + over.dy * depth).isBridge {
                // The road goes on to both sides, so there's something to raise.
                let (rowX, rowY) = (px + over.dx * depth, py + over.dy * depth)
                guard map.state(atOrDefault: rowX - along.dx, rowY - along.dy).isBridge, map.state(atOrDefault: rowX + along.dx, rowY + along.dy).isBridge
                else { return nil }
                depth += 1
            }
            guard Self.leadsToChannel(from: px, py, (-over.dx, -over.dy), on: map),
                Self.leadsToChannel(from: px + over.dx * (depth - 1), py + over.dy * (depth - 1), over, on: map)
            else { return nil }
            return (px, py, depth)
        }
        guard !passages.isEmpty else { return nil }
        let middle = passages[passages.count / 2]
        (self.x, self.y, self.depth, self.runsAcross) = (middle.x, middle.y, middle.depth, runsAcross)
    }

    // The steps from a bridge's tile, back and on, that are bridge too.
    private static func run(from x: Int, _ y: Int, _ way: (dx: Int, dy: Int), on map: TileMap) -> ClosedRange<Int> {
        var first = 0, last = 0
        while map.state(atOrDefault: x + way.dx * (first - 1), y + way.dy * (first - 1)).isBridge { first -= 1 }
        while map.state(atOrDefault: x + way.dx * (last + 1), y + way.dy * (last + 1)).isBridge { last += 1 }
        return first...last
    }

    // Whether open water is next that way, past any lines and tunnels under the water.
    private static func leadsToChannel(from x: Int, _ y: Int, _ way: (dx: Int, dy: Int), on map: TileMap) -> Bool {
        var (x, y) = (x + way.dx, y + way.dy)
        while Vehicles.isUnderwater(map.state(atOrDefault: x, y)) { (x, y) = (x + way.dx, y + way.dy) }
        return Vehicles.isChannel(map, x, y)
    }
}
