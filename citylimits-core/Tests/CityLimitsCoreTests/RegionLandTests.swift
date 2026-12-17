import Testing

@testable import CityLimitsCore

struct RegionLandTests {
    @Test func aQuarterTouchesTwoOthers() {
        let next = RegionLand.Quarter.allCases.map { quarter in Side.allCases.map { quarter.next(to: $0) } }
        #expect(next == [
            [nil, .northeast, .southwest, nil], [nil, nil, .southeast, .northwest], [.northwest, .southeast, nil, nil], [.northeast, nil, nil, .southwest],
        ])
    }

    @Test func theQuartersAreTheLand() {
        let land = RegionLand(seed: 2000)
        #expect(land.map.width == 240 && land.map.height == 200)
        var seen = Set<[Int]>()
        for quarter in RegionLand.Quarter.allCases {
            let map = land.map(of: quarter)
            #expect(map.width == TileMap.defaultWidth && map.height == TileMap.defaultHeight)
            let (left, top) = (quarter.column * map.width, quarter.row * map.height)
            seen.insert([left, top])
            var differing = 0
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y] != land.map[left + x, top + y] { differing += 1 }
            }
            #expect(differing == 0)
        }
        #expect(seen.count == 4)
    }

    /// Everyone in a region grows the land for themselves, so it has to stay the same.
    @Test func aSeedKeepsMakingTheSameLand() {
        let map = RegionLand(seed: 2000).map
        var kinds = [0, 0, 0, 0]
        var fnv: UInt64 = 1_469_598_103_934_665_603
        for y in 0..<map.height {
            for x in 0..<map.width {
                kinds[map[x, y].kind.rawValue] += 1
                fnv = (fnv ^ UInt64(map[x, y].kind.rawValue)) &* 1_099_511_628_211
            }
        }
        #expect(kinds == [21439, 8453, 18108, 0])
        #expect(fnv == 7_369_450_006_427_744_538)
    }

    @Test(arguments: [Int32.min, -1, 0, 1, 2000, .max])
    func citiesOfARegionHaveNeighboursOfTheirOwn(seed: Int32) {
        let land = RegionLand(seed: seed)
        let cities = RegionLand.Quarter.allCases.map { CityNeighbours(map: land.map(of: $0), seed: land.seed(of: $0)).all.map(\.name) }
        #expect(Set(cities).count == 4)
        #expect(Set(RegionLand.Quarter.allCases.map(land.seed(of:))).count == 4)
    }
}
