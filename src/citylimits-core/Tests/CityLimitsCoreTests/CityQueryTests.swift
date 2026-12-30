import CityLimitsText
import Testing

@testable import CityLimitsCore

struct CityQueryTests {
    private func city(seed: Int32 = 1) -> CitySimulation {
        CitySimulation(map: TileMap(width: 30, height: 30, terrain: Array(repeating: .grass, count: 900)), seed: seed, funds: 100_000,
            definitions: .base.withoutGameLocks)
    }

    private func build(_ action: BuildAction, _ x: Int, _ y: Int, in city: CitySimulation) {
        #expect(city.builder.apply(BuildStroke(action, x, y)).changed)
    }

    @Test func bareLandAndOffTheMapHaveNone() {
        let city = city()
        for (x, kind) in TileKind.allCases.enumerated() { city.map.setState(x, 0, TileState(kind)) }
        #expect((0..<TileKind.allCases.count).allSatisfy { CityQuery(city, $0, 0) == nil })
        #expect(CityQuery(city, -1, 0) == nil && CityQuery(city, 0, 30) == nil)
    }

    @Test func everyTileOfABuildingAsksAboutTheSameOne() throws {
        let city = city()
        build(.stadium, 10, 10, in: city)
        let tiles = (0..<900).map { ($0 % 30, $0 / 30) }.filter { city.map[$0.0, $0.1].use == .stadium }
        #expect(tiles.count == 16)
        #expect(Set(tiles.map { CityQuery(city, $0.0, $0.1) }).count == 1)
        let query = try #require(CityQuery(city, tiles[0].0, tiles[0].1))
        #expect(city.map[query.x, query.y].isBuildingCenter && query.isPowered == false && query.condition == nil)
    }

    @Test func aHoleIsPartOfWhatItsIn() throws {
        let city = city()
        build(.policeStation, 10, 10, in: city)
        city.map.setState(11, 11, TileState(.rubble))
        #expect(CityQuery(city, 11, 11)?.condition == .damaged)
        #expect(CityQuery(city, 11, 11) == CityQuery(city, 10, 10))
        city.hazards.flood(11, 11)
        #expect(CityQuery(city, 10, 10)?.condition == .flooded)
        city.hazards.ignite(9, 9)
        #expect(CityQuery(city, 10, 10)?.condition == .burning)
    }

    @Test func onlyABuildingHasAnArchitectAndKeepsIt() throws {
        let city = city()
        build(.road, 2, 2, in: city)
        build(.zoneResidential, 10, 10, in: city)
        #expect(CityQuery(city, 2, 2)?.architect == nil && CityQuery(city, 2, 2)?.isPowered == nil && CityQuery(city, 2, 2)?.isReached == nil)
        #expect(CityQuery(city, 10, 10)?.architect == nil)

        build(.fireStation, 20, 20, in: city)
        let before = try #require(CityQuery(city, 20, 20))
        for _ in 0..<800 { city.tick() }
        let after = try #require(CityQuery(city, 20, 20))
        #expect(before.architect != nil && after.architect == before.architect && after.isSameBuilding(as: before))
        // Somewhere else, or in another city, it's drawn from again.
        build(.fireStation, 20, 25, in: city)
        #expect(CityQuery(city, 20, 25)?.architect != before.architect)
        let other = self.city(seed: 2)
        build(.fireStation, 20, 20, in: other)
        #expect(CityQuery(other, 20, 20)?.architect != before.architect)
    }

    @Test func eachKindOfBuildingTellsWhatOnlyItCan() throws {
        let city = city()
        func details(_ x: Int, _ y: Int) throws -> CityQuery.Details { try #require(CityQuery(city, x, y)).details }
        build(.coalPowerPlant, 5, 5, in: city)
        build(.airport, 14, 5, in: city)
        build(.park, 2, 20, in: city)
        build(.rail, 2, 22, in: city)
        build(.zoneResidential, 25, 25, in: city)
        #expect(try details(5, 5) == .plant(upkeep: 60, supplies: 700, used: 0, capacity: 0))
        #expect(CityQuery(city, 5, 5)?.isPowered == nil)
        #expect(try details(14, 5) == .facility(upkeep: 150, serves: .commercial))
        #expect(try details(2, 20) == .nothingMore)
        #expect(try details(2, 22) == .way(traffic: nil, funding: 100))
        #expect(try details(25, 25) == .zone(level: 0, levels: CityDefinitions.base.zone(.residential).levels, houses: 0, people: 0))
        #expect(city.perform(.setOrdinance("energyConservation", enacted: true)) == .done)
        #expect(try details(5, 5) == .plant(upkeep: 60, supplies: 805, used: 0, capacity: 0))
    }

    @Test func aStationsCoverFallsWithItsFundingPowerAndRoad() throws {
        let city = city()
        build(.fireStation, 10, 10, in: city)
        func cover() throws -> Int? {
            guard case .station(_, _, let cover) = try #require(CityQuery(city, 10, 10)).details else { return nil }
            return cover
        }
        #expect(try cover() == 25)
        // A new road counts before the city's next tick.
        build(.road, 10, 12, in: city)
        #expect(CityQuery(city, 10, 10)?.isReached == true)
        #expect(try cover() == 50)
        city.map.setState(10, 10, city.map[10, 10].powered(true))
        #expect(try cover() == 100)
        city.budget.fireEffect = CityBudget.fullServiceEffect / 2
        #expect(try cover() == 50)
        #expect(try #require(CityQuery(city, 10, 10)).details == .station(upkeep: 100, funding: 50, cover: 50))
    }

    @Test(arguments: [BuildAction.zoneResidential, .zoneCommercial, .zoneIndustrial])
    func aZonesPeopleAreCountedAsTheCitysAre(_ action: BuildAction) throws {
        let city = city()
        build(action, 10, 10, in: city)
        city.map.setState(10, 10, TileState(.grass, action.use, development: 2, zonePart: ZoneLayout.centerPart))
        let spec = city.definitions.zone(action.use)
        guard case .zone(let level, _, let houses, let people) = try #require(CityQuery(city, 9, 9)).details else {
            Issue.record("not a zone")
            return
        }
        let census = CityCensus()
        census.add(action.use, population: spec.population(on: city.map, centerX: 10, centerY: 10))
        census.recordMonth()
        #expect(level == 2 && houses == 0 && people > 0 && people == census.cityPopulation)
    }

    @Test func aPowerLineSaysWhetherItsLive() throws {
        let city = city()
        build(.coalPowerPlant, 5, 5, in: city)
        for x in 8...10 { build(.powerLine, x, 5, in: city) }
        build(.powerLine, 20, 20, in: city)
        for _ in 0..<32 { city.tick() }
        #expect(CityQuery(city, 9, 5)?.isPowered == true && CityQuery(city, 20, 20)?.isPowered == false)
    }

    @Test func gradesChangeWhereMicropolisWordsDo() {
        typealias Grade = CityQuery.Grade
        #expect([0, 79, 80, 149, 150, 250].map(Grade.landValue) == [.low, .low, .medium, .medium, .high, .high])
        #expect([0, 1, 63, 64, 127, 128, 255].map(Grade.trouble) == [.none, .low, .low, .medium, .medium, .high, .high])
    }

    @Test func theWindowsWords() throws {
        let city = city()
        build(.road, 2, 2, in: city)
        build(.zoneResidential, 10, 10, in: city)
        build(.fireStation, 20, 20, in: city)
        func words(_ x: Int, _ y: Int) throws -> GameText.QueryWords { GameText.english.words(for: try #require(CityQuery(city, x, y)), in: city) }
        #expect(try words(2, 2).name == "Road")
        #expect(try words(2, 2).rows.map(\.label) == ["Traffic", "Funding"])
        #expect(try words(2, 2).surroundings.map(\.label) == ["Land value", "Crime", "Pollution"])
        #expect(try words(2, 2).isInBudget && !words(10, 10).isInBudget)
        #expect(try words(10, 10).name == "Residential zone" && words(10, 10).condition == nil)
        #expect(try words(10, 10).rows.first.map { [$0.label, $0.value] } == ["Growth", "Undeveloped"])
        #expect(try words(10, 10).surroundings.prefix(2).map { [$0.label, $0.value] } == [["Power", "No"], ["Road or rail", "No"]])
        // Only what holds a building back is a problem.
        #expect(try words(10, 10).surroundings.map(\.isProblem) == [true, true, false, false, false])
        #expect(try words(20, 20).rows.map(\.label) == ["Upkeep", "Funding", "Cover", "Architect"])
        #expect(try words(20, 20).rows.prefix(3).map(\.value) == ["$100 a year", "100%", "25%"])
        let architect = try #require(words(20, 20).rows.last).value
        #expect(GameText.english.lines(QueryText.architectName).contains(architect))
        city.hazards.ignite(19, 19)
        #expect(try words(20, 20).condition == "On fire")
    }
}
