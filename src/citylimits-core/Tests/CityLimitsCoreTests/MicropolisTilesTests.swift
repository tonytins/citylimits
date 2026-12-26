import Foundation
import Testing

@testable import CityLimitsCore

/// The map as Micropolis' tile numbers: written and read back with nothing lost but a zone's type,
/// which they have no place for.
struct MicropolisTilesTests {
    // Writes the map, reads it back, and compares every tile, its traffic, and its hazard.
    static func expectRoundTrip(_ city: CitySimulation, _ when: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let map = city.map
        let read = try MicropolisTiles.read(MicropolisTiles.words(map, city.hazards, city.traffic), width: map.width, height: map.height)
        var lost: [String] = []
        for y in 0..<map.height {
            for x in 0..<map.width {
                let index = y * map.width + x
                let (tile, back) = (map[x, y].typed(0), read.map[x, y])
                if tile != back { lost.append("\(x), \(y): \(tile) became \(back)") }
                let hazards = [city.hazards.isBurning(x, y), city.hazards.isFlooded(x, y), city.hazards.isRadioactive(x, y)]
                if hazards.count(where: { $0 }) > 1 { lost.append("\(x), \(y): one of its hazards") }
                if city.hazards.hazard(x, y) != read.hazards[index] { lost.append("\(x), \(y): the hazard") }
                if city.traffic.level(x, y) != read.traffic[index] { lost.append("\(x), \(y): the traffic") }
            }
        }
        #expect(lost.isEmpty, "\(when), \(lost.count) lost: \(lost.prefix(5))", sourceLocation: sourceLocation)
    }

    // A town with a port and an airport, growing, burning, and crashing for eight years.
    @Test func aBuiltCityComesBackWhole() throws {
        let city = SimulationParityTests.scriptedPort()
        var busy = 0
        for quarter in 0...32 {
            if quarter > 0 { city.run(steps: CityCalendar.stepsPerYear / 4) }
            busy += city.traffic.levels.count { $0 != .none }
            try Self.expectRoundTrip(city, "in quarter \(quarter)")
        }
        #expect(busy > 0)
    }

    @Test func everyDisasterComesBackWhole() throws {
        let city = SimulationParityTests.scriptedTown(nuclear: true)
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        var seen: Set<Hazard> = []
        var holes = 0
        for round in 0..<3 {
            for disaster in Disaster.allCases { city.strike(disaster) }
            for step in 0..<40 {
                city.run(steps: 20)
                try Self.expectRoundTrip(city, "round \(round), step \(step)")
                for y in 0..<city.map.height {
                    for x in 0..<city.map.width {
                        if let hazard = city.hazards.hazard(x, y) { seen.insert(hazard) }
                        if city.hazards.isHole(x, y) { holes += 1 }
                    }
                }
            }
        }
        #expect(seen == Set(Hazard.allCases))
        #expect(holes > 0)
    }

    @Test func aRealCityAndEveryKindOfTerrainComeBackWhole() throws {
        let bytes = [UInt8](try Data(contentsOf: Fixtures.bridgeport))
        let bridgeport = try MicropolisImport.read(bytes, name: "Bridgeport").city
        try Self.expectRoundTrip(bridgeport, "as imported")
        bridgeport.run(steps: CityCalendar.stepsPerYear)
        try Self.expectRoundTrip(bridgeport, "a year on")
        for seed in Int32(0)..<20 {
            let city = CitySimulation(map: TerrainGenerator.generate(seed: seed), seed: seed, funds: 0)
            try Self.expectRoundTrip(city, "seed \(seed)")
        }
    }

    @Test func aMicropolisCityOpensWithTheModsInstalled() throws {
        let mods = SpecFolders.loadMods(ZoneTypeTests.modding.appendingPathComponent("examples"), onto: .base).definitions
        let with = try CityFiles.read(Fixtures.bridgeport, definitions: mods)
        #expect(with.city.definitions == mods && with.city.ordinances.all.contains { $0.id == "bikeLanes" })
        #expect(with.notes == ["It was played with no mods, and opens with Bylaws, Education, Parks Advisor, Relief Fund, Tourism, so it may play differently."])
        #expect(with.city.budget.roadFunding == CityBudget.fullFunding)

        let without = try CityFiles.read(Fixtures.bridgeport)
        #expect(without.city.definitions == .base && without.notes.isEmpty)
        #expect(with.city.census.cityPopulation == without.city.census.cityPopulation && with.city.treasury.funds == without.city.treasury.funds)
    }

    @Test func everyUseLevelClassAndHouseComesBackWhole() throws {
        // A small building is only power lines here; `SmallBuildingTests` has its way back.
        for use in TileUse.allCases where use != .none && use != .smallBuilding {
            let size = use.footprint
            let levels = [TileUse.residential: 4, .commercial: 5, .industrial: 4][use] ?? 0
            let classes = use == .industrial ? 2 : 4
            for level in 0...levels {
                for valueClass in 0..<(level == 0 ? 1 : classes) {
                    for powered in [false, true] {
                        let map = TileMap(width: 8, height: 8, terrain: Array(repeating: .grass, count: 64))
                        for part in 0..<Footprint.parts(size) {
                            let offset = Footprint.offsetFromCenter(part: part, size: size)
                            let centre = part == Footprint.centerPart(size)
                            map.setState(1 + offset.dx, 1 + offset.dy, TileState(
                                .grass, use, development: centre ? level : 0, zonePart: part, valueClass: centre ? valueClass : 0,
                                house: use == .residential && level == 0 ? part + 1 : 0, powered: powered))
                        }
                        try Self.expectRoundTrip(CitySimulation(map: map, seed: 1, funds: 0), "\(use) level \(level) class \(valueClass)")
                    }
                }
            }
        }
    }

    @Test func aZoneTypeIsWrittenAsItsCoreZone() throws {
        let (city, hotels) = ZoneTypeTests.hotelTown()
        city.run(steps: CityCalendar.stepsPerYear)
        #expect(city.map[hotels[0].x, hotels[0].y].type == 1)
        try Self.expectRoundTrip(city, "a year on")
    }

    @Test func fireOnRadioactiveGroundTakesItsPlace() throws {
        let map = TileMap(width: 8, height: 8, terrain: Array(repeating: .grass, count: 64))
        let city = CitySimulation(map: map, seed: 1, funds: 0)
        for y in 0..<8 { for x in 0..<8 { city.hazards.contaminate(x, y) } }
        city.explode(4, 4)
        #expect(city.hazards.fires.count == 4)
        #expect(city.hazards.radiation.count == 60)
        try Self.expectRoundTrip(city, "after the explosion")
    }

    // Each is a map of grass, 8 by 8, with some tiles' numbers changed.
    static let wrongMaps: [(changes: [(x: Int, y: Int, number: Int)], message: String)] = [
        ([(0, 0, 427)], "map at 0, 0: the commercial centred here runs off the map."),
        ([(3, 3, 423)], "map at 3, 3: part of a commercial has no centre."),
        ([(3, 3, 427), (4, 3, 616)], "map at 4, 3: the industrial centred here overlaps another building."),
        ([(3, 3, 427), (4, 3, 423)], "map at 4, 3: part 0 of a commercial is where part 5 of a commercial should be."),
        ([(3, 3, 427), (4, 3, 250)], "map at 4, 3: a house isn't on an empty residential zone."),
        ([(3, 3, 250)], "map at 3, 3: a house isn't on an empty residential zone."),
        ([(3, 3, 860)], "map at 3, 3: 860 isn't a tile a city has."),
        ([(3, 3, 1023)], "map at 3, 3: 1023 isn't a tile a city has."),
    ]

    @Test(arguments: wrongMaps)
    func aMapThatCantBeRightIsRefused(changes: [(x: Int, y: Int, number: Int)], message: String) {
        var words = Array(repeating: 0, count: 64)
        for change in changes { words[change.y * 8 + change.x] = change.number }
        #expect(throws: FormatError(message)) { try MicropolisTiles.read(words, width: 8, height: 8) }
    }

    @Test func aMapOfTheWrongSizeIsRefused() {
        #expect(throws: FormatError("map: a 8 by 8 map doesn't have 63 tiles.")) {
            try MicropolisTiles.read(Array(repeating: 0, count: 63), width: 8, height: 8)
        }
    }
}
