import Testing
@testable import CityLimitsCore

@Suite struct ShipTests {
    private static let port = (x: 28, y: 30)

    /// A river down the middle of a 40 by 40 map, 11 tiles wide from column 14, with a seaport on its
    /// east bank.
    private static func river(port: Bool = true) -> TileMap {
        let map = TileMap(width: 40, height: 40, terrain: (0..<1600).map { (14..<25).contains($0 % 40) ? .water : .grass })
        if port { build(on: map) }
        return map
    }

    private static func build(on map: TileMap) {
        for part in 0..<16 {
            let offset = Footprint.offsetFromCenter(part: part, size: 4)
            map.setState(Self.port.x + offset.dx, Self.port.y + offset.dy, TileState(.grass, .seaport, zonePart: part))
        }
    }

    private static func fill(_ rows: Range<Int>, _ state: TileState, on map: TileMap) {
        for y in rows { for x in 14..<25 { map.setState(x, y, state) } }
    }

    /// Vehicles with nothing about but ships, and where the ship is after each move.
    private struct Harbour {
        let map: TileMap
        let vehicles = Vehicles()
        var random = SeededGenerator(seed: 1)
        var wrecks: [VehicleEvent] = []

        init(_ map: TileMap) { self.map = map }

        mutating func call() {
            for _ in 0..<100 where vehicles.ship == nil { vehicles.visitSeaport(ShipTests.port.x, ShipTests.port.y, map: map, random: &random) }
        }

        mutating func move(shipwrecks: Bool = false) {
            vehicles.move(step: 0, move: 0, map: map, traffic: TrafficMap(map: map), random: &random, airCrashes: false, shipwrecks: shipwrecks, events: &wrecks)
        }

        /// Moves until something is so, and says whether it was in time.
        mutating func move(until isSo: (Ship?) -> Bool) -> Bool {
            for _ in 0..<5_000 {
                if isSo(vehicles.ship) { return true }
                move()
            }
            return false
        }
    }

    /// Two bridges on Port City's river, with nothing beside them, a tunnel, or a line on each side: ships
    /// once ran along the road and aground.
    @Test(arguments: [[], [TileUse.rail], [.powerLine, .powerLine]])
    func aShipComesInStopsAndLeavesThroughTheBridges(beside: [TileUse]) throws {
        let map = Self.river()
        for row in [10, 18] {
            Self.fill(row..<row + 1, TileState(.water, .road), on: map)
            for (use, step) in zip(beside, [1, -1]) { Self.fill(row + step..<row + step + 1, TileState(.water, use), on: map) }
        }
        // It has to come from the top.
        Self.fill(38..<40, TileState(.grass), on: map)
        var harbour = Harbour(map)
        harbour.call()
        #expect(try #require(harbour.vehicles.ship).tile.y == 0)
        var passed: [Int] = [], stayed = 0, up = 0, moves = 0
        while let ship = harbour.vehicles.ship, moves < 5_000 {
            let (x, y) = ship.tile
            #expect(map[x, y].kind == .water)
            if map[x, y].isBridge {
                #expect(x == 19, "a ship is on the road")
                #expect(harbour.vehicles.openBridges(on: map).contains { $0.y == y }, "a ship is at a bridge that's down")
                if passed.last != y { passed.append(y) }
            }
            if ship.wait > 0 { stayed += 1 }
            if !harbour.vehicles.openBridges(on: map).isEmpty { up += 1 }
            harbour.move()
            moves += 1
        }
        #expect(harbour.vehicles.ship == nil, "the ship never left")
        // In past both, and out past both.
        #expect(passed == [10, 18, 10])
        #expect(stayed == Vehicles.shipStay)
        #expect(up < moves / 2)
    }

    @Test func noShipComesToAPortWithNoWayToIt() {
        // A river dammed at both ends, and one too far from the port.
        let dammed = Self.river()
        Self.fill(0..<2, TileState(.grass), on: dammed)
        Self.fill(38..<40, TileState(.grass), on: dammed)
        let inland = TileMap(width: 60, height: 40, terrain: (0..<2400).map { $0 % 60 >= 45 ? .water : .grass })
        Self.build(on: inland)
        for map in [dammed, inland] {
            var harbour = Harbour(map)
            harbour.call()
            #expect(harbour.vehicles.ship == nil)
        }
    }

    @Test func aShipThatCantGetToItsPortTurnsBack() throws {
        for isDammed in [true, false] {
            let map = Self.river()
            Self.fill(38..<40, TileState(.grass), on: map)
            var harbour = Harbour(map)
            harbour.call()
            #expect(harbour.move { ($0?.tile.y ?? 0) > 8 })
            // The river is filled in ahead of it, or the port goes.
            if isDammed {
                Self.fill(20..<22, TileState(.grass), on: map)
            } else {
                map.setState(Self.port.x, Self.port.y, TileState(.rubble))
            }
            var lowest = 0
            #expect(harbour.move { lowest = max(lowest, $0?.tile.y ?? 0); return $0 == nil })
            #expect(lowest < 12)
        }
    }

    @Test func aShipWithNoWayOutWaitsForOneWithTheBridgesDown() throws {
        let map = Self.river()
        Self.fill(38..<40, TileState(.grass), on: map)
        Self.fill(24..<25, TileState(.water, .road), on: map)
        var harbour = Harbour(map)
        harbour.call()
        #expect(harbour.move { $0?.isLeaving == true })
        Self.fill(10..<12, TileState(.grass), on: map)
        for _ in 0..<1_000 { harbour.move() }
        let held = try #require(harbour.vehicles.ship).tile
        #expect(harbour.vehicles.openBridges(on: map).isEmpty)
        for _ in 0..<1_000 { harbour.move() }
        #expect(try #require(harbour.vehicles.ship).tile == held)
        Self.fill(10..<12, TileState(.water), on: map)
        #expect(harbour.move { $0 == nil })
    }

    @Test func aShipRarelyRunsAgroundAndOnlyByTheShore() {
        // Its way in passes a narrows, by the shore whichever side it takes.
        let map = Self.river()
        for y in 2..<20 { for x in (14..<17).map({ $0 }) + (22..<25).map({ $0 }) { map.setState(x, y, TileState(.grass)) } }
        let lanes = ShipLanes(map)
        var harbour = Harbour(map), called = 0
        for _ in 0..<300_000 {
            if harbour.vehicles.ship == nil {
                harbour.call()
                called += 1
            }
            harbour.move(shipwrecks: true)
        }
        #expect(!harbour.wrecks.isEmpty && harbour.wrecks.count * 3 < called)
        for wreck in harbour.wrecks { #expect(wreck.kind == .shipwreck && lanes.isByShore(wreck.x, wreck.y)) }

        var safe = Harbour(map)
        for _ in 0..<100_000 {
            if safe.vehicles.ship == nil { safe.call() }
            safe.move(shipwrecks: false)
        }
        #expect(safe.wrecks.isEmpty)
    }

    /// Nothing the ship goes by is left out of the save: a city saved and opened in the middle of a trip goes on as it was.
    @Test func aSavedShipGoesOnWithItsTrip() throws {
        let land = TileMap(width: 120, height: 100, terrain: (0..<12_000).map { (50..<61).contains($0 % 120) ? .water : .grass })
        let city = CitySimulation(map: land, seed: 7)
        for part in 0..<16 {
            let offset = Footprint.offsetFromCenter(part: part, size: 4)
            land.setState(64 + offset.dx, 50 + offset.dy, TileState(.grass, .seaport, zonePart: part))
        }
        for x in 50..<61 { land.setState(x, 30, TileState(.water, .road)) }
        for _ in 0..<100 where city.vehicles.ship == nil { city.vehicles.visitSeaport(64, 50, map: land, random: &city.random) }
        #expect(city.vehicles.ship != nil)
        for steps in [150, 90, 40] {
            city.run(steps: steps)
            let opened = try CityFiles.read(bytes: try CityFiles.bytes(city)).city
            #expect(opened.vehicles.ship == city.vehicles.ship)
            for _ in 0..<60 {
                city.tick()
                opened.tick()
                #expect(opened.vehicles.ship == city.vehicles.ship && opened.trips.openBridges == city.trips.openBridges)
            }
        }
    }
}
