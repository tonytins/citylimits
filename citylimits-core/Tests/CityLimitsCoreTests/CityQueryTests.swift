import CityLimitsText
import Testing

@testable import CityLimitsCore

struct CityQueryTests {
    private func city(seed: Int32 = 1) -> CitySimulation {
        CitySimulation(map: TileMap(width: 30, height: 30, terrain: Array(repeating: .grass, count: 900)), seed: seed, funds: 100_000)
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
        #expect(CityQuery(city, 2, 2)?.architect == nil && CityQuery(city, 2, 2)?.isPowered == nil)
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
        #expect(try words(2, 2).rows.map(\.label) == ["Land value", "Crime", "Pollution"])
        #expect(try words(10, 10).name == "Residential zone" && words(10, 10).condition == nil)
        let power = try #require(words(10, 10).rows.first)
        #expect(power.label == "Power" && power.value == "No")
        #expect(try words(20, 20).rows.map(\.label) == ["Power", "Land value", "Crime", "Pollution", "Architect"])
        let architect = try #require(words(20, 20).rows.last).value
        #expect(GameText.english.lines(QueryText.architectName).contains(architect))
        city.hazards.ignite(19, 19)
        #expect(try words(20, 20).condition == "On fire")
    }
}
