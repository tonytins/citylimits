import Testing
@testable import CityLimitsCore

@Suite struct DrawbridgeTests {
    /// A river running down the middle of a 40 by 40 map, 11 tiles wide from column 14.
    private static func river() -> TileMap {
        TileMap(width: 40, height: 40, terrain: (0..<1600).map { (14..<25).contains($0 % 40) ? .water : .grass })
    }

    private static func lay(_ use: TileUse, across row: Int, on map: TileMap) {
        for x in 14..<25 { map.setState(x, row, TileState(.water, use)) }
    }

    private static func ship(_ x: Int, _ y: Int, heading: Int = 1) -> Ship {
        let at = Vehicles.centre(x, y)
        return Ship(x: at.x, y: at.y, frame: heading, newDirection: heading, wayBack: Vehicles.opposite(heading), count: 1)
    }

    @Test func aBridgeOpensInTheMiddleOfItsRiverWhileAShipIsNear() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        let bridge = try #require(Drawbridge(ofBridgeAt: 15, 20, on: map))
        #expect((bridge.x, bridge.y, bridge.depth, bridge.runsAcross) == (19, 20, 1, true))
        #expect(Drawbridge.open(for: Self.ship(19, 25), on: map) == [bridge])
        // 19 tiles off is 304 pixels, and 18 is 288.
        #expect(Drawbridge.open(for: Self.ship(19, 39), on: map).isEmpty)
        #expect(Drawbridge.open(for: Self.ship(19, 38), on: map) == [bridge])
    }

    @Test func bridgesSideBySideOpenAsOne() throws {
        let map = Self.river()
        for row in 20...21 { Self.lay(.road, across: row, on: map) }
        let bridge = try #require(Drawbridge(ofBridgeAt: 16, 21, on: map))
        #expect((bridge.x, bridge.y, bridge.depth) == (19, 20, 2))
        #expect(Drawbridge.open(for: Self.ship(19, 25), on: map) == [bridge])
    }

    @Test func aBridgeDownTheMapOpensToTheSides() throws {
        let map = TileMap(width: 40, height: 40, terrain: (0..<1600).map { (14..<25).contains($0 / 40) ? .water : .grass })
        for y in 14..<25 { map.setState(20, y, TileState(.water, .road)) }
        let bridge = try #require(Drawbridge(ofBridgeAt: 20, 14, on: map))
        #expect((bridge.x, bridge.y, bridge.runsAcross) == (20, 19, false))
        let drawings = MicropolisTiles.openDrawings(of: bridge, on: map)
        #expect(Set(drawings.map { [$0.x, $0.y, $0.number] }) == [
            [20, 18, 2], [20, 19, 2], [20, 20, 2], [20, 17, 948], [21, 17, 949], [20, 21, 950], [21, 21, 951],
        ])
    }

    @Test func aBridgeWithNoWayThroughHasNoOpening() {
        // A stream too narrow for a ship.
        let map = TileMap(width: 12, height: 12, terrain: (0..<144).map { (5...6).contains($0 % 12) ? .water : .grass })
        for x in 5...6 { map.setState(x, 6, TileState(.water, .road)) }
        #expect(Drawbridge(ofBridgeAt: 5, 6, on: map) == nil)
        #expect(Drawbridge(ofBridgeAt: 5, 5, on: map) == nil)
    }

    @Test func theRoadIsRaisedEitherSideOfTheOpening() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        let drawings = MicropolisTiles.openDrawings(of: try #require(Drawbridge(ofBridgeAt: 19, 20, on: map)), on: map)
        #expect(Set(drawings.map { [$0.x, $0.y, $0.number] }) == [
            [18, 20, 2], [19, 20, 2], [20, 20, 2], [17, 20, 828], [17, 19, 829], [21, 20, 830], [21, 19, 831],
        ])
    }

    /// Two bridges on Port City's river, with nothing beside them, a tunnel, or a line on each side: ships
    /// ran along the road and aground.
    @Test(arguments: [[], [TileUse.rail], [.powerLine, .powerLine]])
    func shipsGetPastBridgesOnlyWhereTheyOpen(beside: [TileUse]) throws {
        let map = Self.river()
        for row in [16, 22] {
            Self.lay(.road, across: row, on: map)
            for (use, step) in zip(beside, [1, -1]) { Self.lay(use, across: row + step, on: map) }
        }
        let traffic = TrafficMap(map: map)
        for seed in 1...20 {
            let vehicles = Vehicles()
            vehicles.ship = Self.ship(19, 30)
            var random = SeededGenerator(seed: Int32(seed)), events: [VehicleEvent] = [], passed = false
            for step in 0..<20_000 where !passed {
                vehicles.move(step: step / 2, move: step % 2, map: map, traffic: traffic, random: &random, airCrashes: true, shipwrecks: true, events: &events)
                let ship = try #require(vehicles.ship, "the ship with seed \(seed) was lost")
                let (x, y) = (ship.x / 16, ship.y / 16)
                if map[x, y].isBridge { try #require(x == 19, "a ship is on the road, with seed \(seed)") }
                passed = y < 14
            }
            #expect(passed, "the ship with seed \(seed) never got past")
        }
    }

    @Test func noTripCrossesABridgeThatIsUp() throws {
        // Homes on the west bank and an industrial zone on the east, joined by the bridge alone.
        let map = Self.river()
        for x in 12..<27 { map.setState(x, 20, TileState(map[x, 20].kind, .road)) }
        let definitions = CityDefinitions.base
        for (use, x) in [(TileUse.residential, 11), (.industrial, 27)] {
            for part in 0..<9 {
                let offset = Footprint.offsetFromCenter(part: part, size: 3)
                map.setState(x + offset.dx, 18 + offset.dy, TileState(.grass, use, zonePart: part))
            }
        }
        let bridge = try #require(Drawbridge(ofBridgeAt: 15, 20, on: map))
        func arrivals(_ open: [Drawbridge]) -> Int {
            let trips = TripPlanner()
            trips.openBridges = open
            var random = SeededGenerator(seed: 1)
            return (0..<200).count { _ in trips.drive(map: map, definitions: definitions, random: &random, centerX: 11, centerY: 18) == .arrived }
        }
        #expect(arrivals([]) > 0)
        #expect(arrivals([bridge]) == 0)
    }

    @Test func aCityHoldsItsTripsWhileAShipIsNear() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        let city = CitySimulation(map: map, seed: 1)
        city.vehicles.ship = Self.ship(19, 25)
        // Up to the scan's first band.
        for _ in 0..<2 { city.tick() }
        #expect(city.trips.openBridges.map(\.y) == [20])
        city.vehicles.ship = nil
        for _ in 0..<CityCalendar.stepsPerCount { city.tick() }
        #expect(city.trips.openBridges.isEmpty)
    }

    @Test func aShipLeftOnARoadByAnEarlierVersionGetsOff() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        Self.lay(.rail, across: 21, on: map)
        let vehicles = Vehicles(), traffic = TrafficMap(map: map)
        vehicles.ship = Self.ship(16, 20, heading: 3)
        var random = SeededGenerator(seed: 1), events: [VehicleEvent] = []
        for step in 0..<200 {
            vehicles.move(step: step / 2, move: step % 2, map: map, traffic: traffic, random: &random, airCrashes: true, shipwrecks: true, events: &events)
        }
        let ship = try #require(vehicles.ship)
        #expect(!map[ship.x / 16, ship.y / 16].isBridge)
    }
}
