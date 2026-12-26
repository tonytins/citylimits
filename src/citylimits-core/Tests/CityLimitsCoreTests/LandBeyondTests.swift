import Testing

@testable import CityLimitsCore

struct LandBeyondTests {
    private func kinds(_ map: TileMap) -> [TileKind] { (0..<map.height).flatMap { y in (0..<map.width).map { map[$0, y].kind } } }

    @Test func theCityIsInTheMiddleOfTheSameLandEachTime() {
        for seed: Int32 in [1, 7, 2000, -5] {
            let city = TerrainGenerator.generate(seed: seed)
            let before = kinds(city)
            let map = LandBeyond.map(around: city, seed: seed)
            #expect(map.width == 360 && map.height == 300)
            #expect(kinds(map) == kinds(LandBeyond.map(around: city, seed: seed)))
            var differing = 0
            for y in 0..<100 {
                for x in 0..<120 where map[120 + x, 100 + y].kind != city[x, y].kind { differing += 1 }
            }
            #expect(differing == 0 && kinds(city) == before)
        }
    }

    /// Water at the city's edge has water past it, and land has land, on every side.
    @Test func waterCarriesOnPastTheEdge() {
        for settings in [TerrainSettings(middle: .river), TerrainSettings(sea: [.north, .west], middle: .river), TerrainSettings(sea: Set(Side.allCases))] {
            let city = TerrainGenerator.generate(seed: 42, settings: settings)
            let map = LandBeyond.map(around: city, seed: 42)
            var pairs: [(TileKind, TileKind)] = []
            for x in 120..<240 { pairs += [(map[x, 100].kind, map[x, 99].kind), (map[x, 199].kind, map[x, 200].kind)] }
            for y in 100..<200 { pairs += [(map[120, y].kind, map[119, y].kind), (map[239, y].kind, map[240, y].kind)] }
            #expect(pairs.contains { $0.0 == .water })
            #expect(!pairs.contains { ($0.0 == .water) != ($0.1 == .water) })
        }
    }

    @Test func aRiverRunsOnToTheEndOfTheLand() {
        let city = TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12_000))
        for y in 0..<100 { for x in 50..<60 { city.setState(x, y, TileState(.water)) } }
        let map = LandBeyond.map(around: city, seed: 3)
        for y in 0..<300 { #expect((0..<360).contains { map[$0, y].kind == .water }, "row \(y)") }
    }

    /// The far shore of a sea is land again, or a neighbour would have nowhere to be.
    @Test func aSeaHasAnotherShore() {
        let city = TileMap(width: 120, height: 100, terrain: Array(repeating: .water, count: 12_000))
        let map = LandBeyond.map(around: city, seed: 3)
        #expect(map[180, 99].kind == .water)
        let dry = kinds(map).filter { $0 != .water }.count
        #expect(dry > 50_000)
    }

    /// Each city of a region is in the middle of its own part, with the others where they are.
    @Test func theCitiesOfARegionSeeTheSameLand() {
        let land = RegionLand(seed: 2000)
        // Growing it is slow in a debug build, and these three have every place a city can be in.
        let maps = [RegionLand.Quarter.northwest, .northeast, .southwest].map { ($0, LandBeyond.map(around: $0, of: land)) }
        for (quarter, map) in maps {
            #expect(map.width == 360 && map.height == 300)
            var differing = 0
            for other in land.size.quarters {
                let ground = land.map(of: other)
                let (left, top) = ((1 + land.size.column(of: other) - land.size.column(of: quarter)) * 120, (1 + land.size.row(of: other) - land.size.row(of: quarter)) * 100)
                for y in 0..<100 { for x in 0..<120 where map[left + x, top + y].kind != ground[x, y].kind { differing += 1 } }
            }
            #expect(differing == 0)
        }
        // The two on the north side have the same land past it.
        let (west, east) = (maps[0].1, maps[1].1)
        #expect((0..<100).allSatisfy { y in (0..<240).allSatisfy { west[120 + $0, y] == east[$0, y] } })
        // It has a region's share of woods, not one city's.
        let trees = (0..<100).reduce(0) { count, y in count + (0..<360).count { west[$0, y].kind == .trees } }
        #expect((7_000...20_000).contains(trees), "\(trees) of 36,000")
    }

    @Test func aTinyMapHasLandAroundItToo() {
        let city = TileMap(width: 1, height: 2, terrain: [.water, .grass])
        let map = LandBeyond.map(around: city, seed: 9)
        #expect(map.width == 3 && map.height == 6 && map[1, 2].kind == .water && map[1, 3].kind == .grass)
    }
}
