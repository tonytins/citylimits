/// What the Query tool tells of something the city has built: where it stands and how it's doing.
public struct CityQuery: Hashable, Sendable {
    /// How a place stands on one of the city's maps, whose scores have no unit.
    public enum Grade: Hashable, Sendable {
        case none
        case low
        case medium
        case high

        // Micropolis' own words for a place change at these.
        static func landValue(_ value: Int) -> Grade { value < 80 ? .low : value < 150 ? .medium : .high }
        static func trouble(_ value: Int) -> Grade { value <= 0 ? .none : value < 64 ? .low : value < 128 ? .medium : .high }
    }

    /// What's wrong at a place, the most pressing first.
    public enum Condition: Hashable, Sendable {
        case burning
        case flooded
        case radioactive
        case damaged
    }

    /// The centre of the zone or building, or the tile itself.
    public let x: Int
    public let y: Int
    public let state: TileState
    /// What's wrong with any part of it, or nil when nothing is.
    public let condition: Condition?
    /// Whether it has power, or nil for what doesn't need it.
    public let isPowered: Bool?
    public let landValue: Grade
    public let crime: Grade
    public let pollution: Grade
    /// A number for picking who drew it up, the same for as long as it stands there, or nil when
    /// there's no building. It means nothing to the city.
    public let architect: UInt64?

    /// Reads what's built at a tile, or whose wreckage it is; nil for bare land and off the map.
    public init?(_ city: CitySimulation, _ x: Int, _ y: Int) {
        let map = city.map
        guard map.contains(x, y) else { return nil }
        let center = city.hazards.holeOwner(x, y) ?? map.centerOf(x, y)
        guard map.contains(center.x, center.y) else { return nil }
        let state = map[center.x, center.y]
        guard state.use != .none else { return nil }
        (self.x, self.y, self.state) = (center.x, center.y, state)
        condition = Self.condition(of: state, city.hazards, center.x, center.y)
        isPowered = state.hasFootprint ? state.powered : nil
        landValue = .landValue(city.maps.landValue(center.x, center.y))
        crime = .trouble(city.maps.crime(center.x, center.y))
        pollution = .trouble(city.maps.pollution(center.x, center.y))

        let isBuilt = state.isZoned
            ? city.definitions.zone(of: state, on: map).population(on: map, centerX: center.x, centerY: center.y) > 0 : state.hasFootprint
        if isBuilt {
            var hash = FNV1a()
            for number in [Int(city.seed), center.x, center.y, state.use.rawValue] { hash.add(number: UInt64(bitPattern: Int64(number))) }
            architect = hash.value
        } else {
            architect = nil
        }
    }

    /// Whether this is what `other` read, however it has changed since.
    public func isSameBuilding(as other: CityQuery) -> Bool {
        (x, y) == (other.x, other.y) && state.use == other.state.use
    }

    private static func condition(of state: TileState, _ hazards: Hazards, _ x: Int, _ y: Int) -> Condition? {
        let size = state.use.footprint
        let tiles = size == 1 ? [(x, y)] : (0..<Footprint.parts(size)).map { part in
            let offset = Footprint.offsetFromCenter(part: part, size: size)
            return (x + offset.dx, y + offset.dy)
        }
        if tiles.contains(where: { hazards.isBurning($0.0, $0.1) }) { return .burning }
        if tiles.contains(where: { hazards.isFlooded($0.0, $0.1) }) { return .flooded }
        if tiles.contains(where: { hazards.isRadioactive($0.0, $0.1) }) { return .radioactive }
        return tiles.contains { hazards.isHole($0.0, $0.1) } ? .damaged : nil
    }
}
