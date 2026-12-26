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

    /// A ship leaving the map.
    private static func ship(_ x: Int, _ y: Int, heading: Int = 1) -> Ship {
        let at = Vehicles.centre(x, y)
        return Ship(x: at.x, y: at.y, frame: heading, newDirection: heading, count: 1)
    }

    @Test func aBridgeOpensInTheMiddleOfItsRiverForAShipOnItsWay() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        let bridge = try #require(Drawbridge(ofBridgeAt: 15, 20, on: map))
        #expect((bridge.x, bridge.y, bridge.depth, bridge.runsAcross) == (19, 20, 1, true))
        // Ships from below go up and out at the top, once the bottom is dammed.
        for x in 14..<25 { map.setState(x, 39, TileState(.grass)) }
        let pilot = ShipPilot()
        #expect(pilot.openBridges(for: Self.ship(19, 26), on: map) == [bridge])
        #expect(pilot.openBridges(for: Self.ship(19, 27), on: map).isEmpty)
        // It's up until the ship is clear of it, and then not for a ship going away.
        #expect(pilot.openBridges(for: Self.ship(19, 18), on: map) == [bridge])
        #expect(pilot.openBridges(for: Self.ship(19, 17), on: map).isEmpty)
        // One that's stopped holds nobody up.
        var stopped = Self.ship(19, 25)
        stopped.wait = 10
        #expect(pilot.openBridges(for: stopped, on: map).isEmpty)
    }

    @Test func bridgesSideBySideOpenAsOne() throws {
        let map = Self.river()
        for row in 20...21 { Self.lay(.road, across: row, on: map) }
        let bridge = try #require(Drawbridge(ofBridgeAt: 16, 21, on: map))
        #expect((bridge.x, bridge.y, bridge.depth) == (19, 20, 2))
        for x in 14..<25 { map.setState(x, 39, TileState(.grass)) }
        #expect(ShipPilot().openBridges(for: Self.ship(19, 25), on: map) == [bridge])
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

    @Test func aCityHoldsItsTripsWhileAShipGoesThrough() throws {
        let map = Self.river()
        Self.lay(.road, across: 20, on: map)
        for x in 14..<25 { map.setState(x, 39, TileState(.grass)) }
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
        for step in 0..<60 {
            vehicles.move(step: step / 2, move: step % 2, map: map, traffic: traffic, random: &random, airCrashes: true, shipwrecks: false, events: &events)
        }
        let ship = try #require(vehicles.ship)
        #expect(!map[ship.x / 16, ship.y / 16].isBridge)
    }
}
