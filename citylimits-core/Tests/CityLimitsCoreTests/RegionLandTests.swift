import Testing

@testable import CityLimitsCore

struct RegionLandTests {
    @Test func aQuarterTouchesTwoOthers() {
        let next = RegionLand.Quarter.allCases.map { quarter in Side.allCases.map { quarter.next(to: $0) } }
        #expect(next == [
            [nil, .northeast, .southwest, nil], [nil, nil, .southeast, .northwest], [.northwest, .southeast, nil, nil], [.northeast, nil, nil, .southwest],
        ])
    }

    @Test func aQuartersDiagonalIsPastTwoSides() {
        for quarter in RegionLand.Quarter.allCases {
            let beside = Side.allCases.compactMap { quarter.next(to: $0) }
            #expect(!beside.contains(quarter.diagonal) && quarter.diagonal != quarter && quarter.diagonal.diagonal == quarter)
        }
    }

    @Test func theQuartersAreTheLand() {
        let land = RegionLand(seed: 2000)
        let whole = land.map
        #expect(whole.width == 240 && whole.height == 200)
        var seen = Set<[Int]>()
        for quarter in RegionLand.Quarter.allCases {
            let map = land.map(of: quarter)
            #expect(map.width == TileMap.defaultWidth && map.height == TileMap.defaultHeight)
            let (left, top) = (quarter.column * map.width, quarter.row * map.height)
            seen.insert([left, top])
            var differing = 0
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y] != whole[left + x, top + y] { differing += 1 }
            }
            #expect(differing == 0)
        }
        #expect(seen.count == 4)
    }

    /// Regions from before they kept their land grow it each time, so it has to stay the same.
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

    @Test func shapedLandComesBackFromItsText() throws {
        let draft = LandDraft(seed: 7, settings: TerrainSettings(sea: [.north], middle: .river), isRegion: true)
        draft.paint(.trees, from: (100, 150), to: (140, 150), size: 3)
        draft.paint(.water, from: (110, 90), to: (130, 110), size: 7)
        let land = RegionLand(seed: draft.seed, map: draft.map)
        #expect(land != RegionLand(seed: 7) && land.text.utf8.count == RegionLand.textBytes)
        #expect(try RegionLand(seed: 7, text: land.text) == land)
        #expect(try RegionLand(seed: 7, text: String(land.text.dropLast())) == land)
        // The paint crosses the middle, so every quarter has some of it.
        for (quarter, x, y) in [(RegionLand.Quarter.northwest, 119, 99), (.northeast, 0, 99), (.southwest, 119, 0), (.southeast, 0, 0)] {
            #expect(land.map(of: quarter)[x, y].kind == .water)
        }
    }

    @Test func aDraftForARegionStartsAsItsSeedGrows() {
        let draft = LandDraft(seed: 2000, isRegion: true)
        #expect(RegionLand(seed: 2000, map: draft.map) == RegionLand(seed: 2000))
        draft.startAgain(seed: 5)
        #expect(RegionLand(seed: 5, map: draft.map) == RegionLand(seed: 5))
    }

    @Test func textThatIsNoLandIsRefused() {
        let text = RegionLand(seed: 2000).text
        for wrong in ["", "\n", String(text.dropFirst()), String(text.dropFirst(241)), text + "\n", text + text, "x" + text.dropFirst(), "é" + text.dropFirst(2)] {
            #expect(throws: FormatError.self) { try RegionLand(seed: 2000, text: wrong) }
        }
    }

    @Test(arguments: [Int32.min, -1, 0, 1, 2000, .max])
    func citiesOfARegionHaveNeighboursOfTheirOwn(seed: Int32) {
        let land = RegionLand(seed: seed)
        let cities = RegionLand.Quarter.allCases.map { CityNeighbours(map: land.map(of: $0), seed: land.seed(of: $0)).all.map(\.name) }
        #expect(Set(cities).count == 4)
        #expect(Set(RegionLand.Quarter.allCases.map(land.seed(of:))).count == 4)
    }
}
