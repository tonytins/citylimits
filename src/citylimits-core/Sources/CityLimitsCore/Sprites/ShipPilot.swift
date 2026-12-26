/// Where ships can sail on a map as it stands: open water, over lines and tunnels, and through
/// bridges where they open.
struct ShipLanes {
    private enum Lane {
        case none, open
        /// Open, but near enough to land to run aground on it.
        case byShore
        /// Where a bridge opens, for ships going north and south, or east and west.
        case passage(isDown: Bool)
    }

    // How near land a ship is by the shore, in tiles.
    private static let shoreReach = 2
    // How far from a seaport a ship can stop for it. The water nearest land is too shallow to sail.
    private static let dockReach = 4
    // What a step costs: about its length, and more by the shore, so ships keep off it where they can.
    private static let straightCost = 2
    private static let diagonalCost = 3
    private static let shoreCost = 2

    let map: TileMap
    // The map's count of changes to its water when this was worked out.
    private let waterChanges: Int
    private let lanes: [Lane]

    init(_ map: TileMap) {
        self.map = map
        waterChanges = map.waterChanges
        var lanes = Array(repeating: Lane.none, count: map.width * map.height)
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].kind == .water {
                if map[x, y].isBridge {
                    guard let bridge = Drawbridge(ofBridgeAt: x, y, on: map), bridge.isPassage(x, y) else { continue }
                    lanes[y * map.width + x] = .passage(isDown: bridge.runsAcross)
                } else if Vehicles.isChannel(map, x, y) || Vehicles.isUnderwater(map[x, y]) {
                    lanes[y * map.width + x] = Self.isByShore(x, y, on: map) ? .byShore : .open
                }
            }
        }
        self.lanes = lanes
    }

    func isCurrent(for map: TileMap) -> Bool { self.map === map && waterChanges == map.waterChanges }

    private static func isByShore(_ x: Int, _ y: Int, on map: TileMap) -> Bool {
        (y - shoreReach...y + shoreReach).contains { row in
            (x - shoreReach...x + shoreReach).contains { map.state(atOrDefault: $0, row, fallback: TileState(.water)).kind != .water }
        }
    }

    private func lane(_ x: Int, _ y: Int) -> Lane { map.contains(x, y) ? lanes[y * map.width + x] : .none }

    /// Whether a ship can be on a tile.
    func canSail(_ x: Int, _ y: Int) -> Bool {
        if case .none = lane(x, y) { false } else { true }
    }

    func isByShore(_ x: Int, _ y: Int) -> Bool {
        if case .byShore = lane(x, y) { true } else { false }
    }

    // Open water, by the shore or off it, and so not in a bridge's opening.
    private func isOpen(_ x: Int, _ y: Int) -> Bool {
        switch lane(x, y) {
        case .open, .byShore: true
        case .none, .passage: false
        }
    }

    /// The ways to some of the water, for a ship from anywhere that leads there.
    func field(to goals: [(x: Int, y: Int)]) -> PathField {
        PathField(width: map.width, height: map.height, to: goals) { x, y, way in
            let next = (x: x + way.dx, y: y + way.dy)
            for lane in [lane(x, y), lane(next.x, next.y)] {
                switch lane {
                case .none: return nil
                case .open, .byShore: break
                // Straight through an opening, not along the road.
                case .passage(let isDown): guard isDown ? way.dx == 0 : way.dy == 0 else { return nil }
                }
            }
            return (way.isDiagonal ? Self.diagonalCost : Self.straightCost) + (isByShore(next.x, next.y) ? Self.shoreCost : 0)
        }
    }

    /// The water at the map's edges, where ships come and go.
    var edges: [(x: Int, y: Int)] {
        let (right, bottom) = (map.width - 1, map.height - 1)
        return ((0...right).flatMap { [($0, 0), ($0, bottom)] } + (0...bottom).flatMap { [(0, $0), (right, $0)] }).filter { isOpen($0.0, $0.1) }
    }

    /// Whether a seaport stands with its centre on a tile.
    func hasPort(at place: (x: Int, y: Int)) -> Bool {
        let state = map.state(atOrDefault: place.x, place.y)
        return state.use == .seaport && state.isBuildingCenter
    }

    /// The water a ship can stop on for a seaport, by its centre; none when it isn't there any more.
    /// It's clear of where bridges open, which a ship that's stopped would keep up.
    func docks(of port: (x: Int, y: Int)) -> [(x: Int, y: Int)] {
        let size = TileUse.seaport.footprint, corner = Footprint.offsetFromCenter(part: 0, size: size)
        let (left, top) = (port.x + corner.dx, port.y + corner.dy)
        guard hasPort(at: port) else { return [] }
        return (top - Self.dockReach..<top + size + Self.dockReach).flatMap { y in
            (left - Self.dockReach..<left + size + Self.dockReach).map { ($0, y) }
        }.filter { isOpen($0.0, $0.1) && Drawbridge.near($0.0, $0.1, on: map).isEmpty }
    }
}

/// Finds ships their way: in from an edge of the map to a seaport, and out again. What it knows
/// follows from the map and the ship, and is only kept to save working it out again, so none of it
/// is saved with the city.
final class ShipPilot {
    /// How many tiles ahead of a ship a bridge on its way goes up.
    private static let bridgeLead = 6

    private enum Goal: Equatable {
        case port(x: Int, y: Int)
        case edge
    }

    private var lanes: ShipLanes?
    private var ways: (goal: Goal, field: PathField)?

    private func currentLanes(_ map: TileMap) -> ShipLanes {
        if let lanes, lanes.isCurrent(for: map) { return lanes }
        let current = ShipLanes(map)
        (lanes, ways) = (current, nil)
        return current
    }

    private func field(to goal: Goal, on map: TileMap) -> PathField {
        let lanes = currentLanes(map)
        // The port may go, and come back, without the water changing.
        let isThere = switch goal {
        case .port(let x, let y): lanes.hasPort(at: (x, y))
        case .edge: true
        }
        guard isThere else { return lanes.field(to: []) }
        if let ways, ways.goal == goal { return ways.field }
        let field = switch goal {
        case .port(let x, let y): lanes.field(to: lanes.docks(of: (x, y)))
        case .edge: lanes.field(to: lanes.edges)
        }
        ways = (goal, field)
        return field
    }

    private func field(for ship: Ship, on map: TileMap) -> PathField {
        field(to: ship.isLeaving ? .edge : .port(x: ship.portX, y: ship.portY), on: map)
    }

    /// Where a ship for a port comes in from one edge of the map, the nearest place there with a way
    /// to it, or nil when there's none. `inwards` is the way in from that edge.
    func arrival(for port: (x: Int, y: Int), inwards: Way, on map: TileMap) -> (x: Int, y: Int)? {
        let lanes = currentLanes(map), field = field(to: .port(x: port.x, y: port.y), on: map)
        let isOnEdge: ((x: Int, y: Int)) -> Bool = { !map.contains($0.x - inwards.dx, $0.y - inwards.dy) }
        return lanes.edges.filter(isOnEdge).compactMap { at in field.cost(from: at.x, at.y).map { (at, $0) } }.min { $0.1 < $1.1 }?.0
    }

    /// Whether a ship has come to where it was going: the port, or the edge of the map.
    func hasArrived(_ ship: Ship, on map: TileMap) -> Bool {
        field(for: ship, on: map).cost(from: ship.tile.x, ship.tile.y) == 0
    }

    /// The way a ship goes next, or nil when there's nowhere to go. At the edge of the map that's off it.
    func way(for ship: Ship, on map: TileMap) -> Way? {
        let field = field(for: ship, on: map), (x, y) = ship.tile
        let facing = Way(rawValue: ship.frame) ?? .north
        if ship.isLeaving, field.cost(from: x, y) == 0 {
            return Way.allCases.filter { !$0.isDiagonal && !map.contains(x + $0.dx, y + $0.dy) }.min { $0.turn(to: facing) < $1.turn(to: facing) }
        }
        if let way = field.step(from: x, y, facing: facing) { return way }
        // Where no ship should be, such as on a road built under it, it gets off the shortest way.
        guard !currentLanes(map).canSail(x, y) else { return nil }
        return Way.allCases.compactMap { way in field.cost(from: x + way.dx, y + way.dy).map { (way, $0) } }.min { $0.1 < $1.1 }?.0
    }

    /// Whether a ship is near enough to land to run aground.
    func isByShore(_ ship: Ship, on map: TileMap) -> Bool { currentLanes(map).isByShore(ship.tile.x, ship.tile.y) }

    /// The bridges that are up for a ship: those it comes to soon on its way, and one it hasn't
    /// cleared yet.
    func openBridges(for ship: Ship, on map: TileMap) -> [Drawbridge] {
        let (x, y) = ship.tile
        var open = Drawbridge.near(x, y, on: map)
        // One that's stopped isn't on its way yet.
        guard ship.wait == 0 else { return open }
        for tile in field(for: ship, on: map).path(from: x, y, facing: Way(rawValue: ship.newDirection) ?? .north, most: Self.bridgeLead) {
            if let bridge = Drawbridge(ofBridgeAt: tile.x, tile.y, on: map), !open.contains(bridge) { open.append(bridge) }
        }
        return open
    }
}
