import Testing

@testable import CityLimitsCore

struct RegionLandTests {
    @Test func aQuarterOfFourTouchesTwoOthers() {
        let size = RegionLand.Size.four
        let next = size.quarters.map { quarter in Side.allCases.map { size.quarter(beside: quarter, on: $0) } }
        #expect(next == [
            [nil, .northeast, .southwest, nil], [nil, nil, .southeast, .northwest], [.northwest, .southeast, nil, nil], [.northeast, nil, nil, .southwest],
        ])
        #expect(size.quarter(beside: .northwest, toward: .southeast) == .southeast && size.quarter(beside: .southwest, toward: .northeast) == .northeast)
        #expect(size.quarter(beside: .northwest, toward: .northeast) == nil && size.quarter(beside: .northwest, toward: .middle) == nil)
    }

    @Test func theMiddleOfNineTouchesTheOtherEight() {
        let size = RegionLand.Size.nine
        for way in RegionLand.Quarter.allCases where way != .middle { #expect(size.quarter(beside: .middle, toward: way) == way) }
        #expect(Side.allCases.map { size.quarter(beside: .middle, on: $0) } == [.north, .east, .south, .west])
        #expect(Side.allCases.map { size.quarter(beside: .northwest, on: $0) } == [nil, .north, .west, nil])
        #expect(Side.allCases.map { size.quarter(beside: .east, on: $0) } == [.northeast, nil, .southeast, .middle])
        #expect(size.quarter(beside: .southeast, toward: .northwest) == .middle && size.quarter(beside: .south, toward: .northeast) == .east)
    }

    @Test(arguments: RegionLand.Size.allCases)
    func aQuarterIsBesideTheOnesBesideIt(size: RegionLand.Size) {
        #expect(size.quarters.count == size.count && size.quarters.map(\.number) == size.quarters.map(\.number).sorted())
        for quarter in size.quarters {
            for side in Side.allCases {
                guard let other = size.quarter(beside: quarter, on: side) else { continue }
                #expect(size.quarter(beside: other, on: side.opposite) == quarter)
            }
        }
    }

    @Test(arguments: RegionLand.Size.allCases)
    func theQuartersAreTheLand(size: RegionLand.Size) {
        let land = RegionLand(seed: 2000, size: size)
        let whole = land.map
        #expect(land.size == size && whole.width == 120 * size.across && whole.height == 100 * size.across)
        var seen = Set<[Int]>()
        for quarter in size.quarters {
            let map = land.map(of: quarter)
            #expect(map.width == TileMap.defaultWidth && map.height == TileMap.defaultHeight)
            let (left, top) = (size.column(of: quarter) * map.width, size.row(of: quarter) * map.height)
            seen.insert([left, top])
            var differing = 0
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y] != whole[left + x, top + y] { differing += 1 }
            }
            #expect(differing == 0)
        }
        #expect(seen.count == size.count)
    }

    /// What's already on the Neighbours map around a city is land for nine, with the city in the middle.
    @Test func theLandAroundACityIsLandForNine() throws {
        let city = TerrainGenerator.generate(seed: 42)
        let land = RegionLand(seed: 42, map: LandBeyond.map(around: city, seed: 42))
        #expect(land.size == .nine)
        let middle = land.map(of: .middle)
        #expect((0..<city.height).allSatisfy { y in (0..<city.width).allSatisfy { middle[$0, y].kind == city[$0, y].kind } })
        #expect(land.text.utf8.count == RegionLand.Size.nine.textBytes)
        #expect(try RegionLand(seed: 42, size: .nine, text: land.text) == land)
        #expect(throws: FormatError.self) { try RegionLand(seed: 42, size: .four, text: land.text) }
        // One in the middle sees the nine and nothing past them.
        #expect(RegionLand(seed: 42, map: LandBeyond.map(around: .middle, of: land)) == land)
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
        #expect(land != RegionLand(seed: 7) && land.text.utf8.count == RegionLand.Size.four.textBytes)
        #expect(try RegionLand(seed: 7, size: .four, text: land.text) == land)
        #expect(try RegionLand(seed: 7, size: .four, text: String(land.text.dropLast())) == land)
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
            #expect(throws: FormatError.self) { try RegionLand(seed: 2000, size: .four, text: wrong) }
        }
    }

    @Test(arguments: [(Int32.min, .four), (-1, .four), (0, .four), (1, .four), (2000, .four), (.max, .four), (2000, .nine), (.max, .nine)] as [(Int32, RegionLand.Size)])
    func citiesOfARegionHaveNeighboursOfTheirOwn(seed: Int32, size: RegionLand.Size) {
        let land = RegionLand(seed: seed, size: size)
        let cities = size.quarters.map { CityNeighbours(map: land.map(of: $0), seed: land.seed(of: $0)).all.map(\.name) }
        #expect(Set(cities).count == size.count)
        #expect(Set(size.quarters.map(land.seed(of:))).count == size.count)
    }
}
