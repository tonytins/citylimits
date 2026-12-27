import Testing

@testable import CityLimitsCore

struct TownBeyondTests {
    private static let crossings: [Int: Connections] = [20: .road, 70: .rail, 75: [.power, .road]]

    private static func town(_ side: Side, lots: Int, seed: Int32 = 2000, crossings: [Int: Connections] = [:]) -> (before: TileMap, after: TileMap) {
        let city = TerrainGenerator.generate(seed: seed)
        let map = LandBeyond.map(around: city, seed: seed)
        let before = map.ground()
        LandBeyond.settle(side, lots: lots, seed: seed, crossings: crossings, on: map)
        return (before, map)
    }

    private static func built(_ map: TileMap) -> [Int: TileUse] {
        var found: [Int: TileUse] = [:]
        for y in 0..<map.height { for x in 0..<map.width where map[x, y].use != .none { found[y * map.width + x] = map[x, y].use } }
        return found
    }

    @Test(arguments: Side.allCases, [Int32(1), 7, 2000, -5])
    func aTownIsOnItsOwnSideAndTheSameEachTime(side: Side, seed: Int32) {
        let (before, map) = Self.town(side, lots: 60, seed: seed, crossings: Self.crossings)
        let land = switch side {
        case .north: TileRect(x: 120, y: 0, width: 120, height: 100)
        case .east: TileRect(x: 240, y: 100, width: 120, height: 100)
        case .south: TileRect(x: 120, y: 200, width: 120, height: 100)
        case .west: TileRect(x: 0, y: 100, width: 120, height: 100)
        }
        let built = Self.built(map)
        #expect(built.keys.allSatisfy { land.contains($0 % map.width, $0 / map.width) })
        #expect(built.values.contains(.residential) && built.values.contains(.commercial))
        #expect(built == Self.built(Self.town(side, lots: 60, seed: seed, crossings: Self.crossings).after))
        // The land under it is as it was, and no home is in the water.
        #expect(built.allSatisfy { place, use in
            let (x, y) = (place % map.width, place / map.width)
            return map[x, y].kind == before[x, y].kind && (!use.isZone || before[x, y].kind != .water)
        })
    }

    @Test func aTownThatGrowsKeepsWhatItHad() {
        let (small, large) = (Self.built(Self.town(.north, lots: 20).after), Self.built(Self.town(.north, lots: 120).after))
        #expect(small.values.count { $0.isZone } == 20 * ZoneLayout.parts && large.values.count { $0.isZone } == 120 * ZoneLayout.parts)
        #expect(small.allSatisfy { large[$0.key] == $0.value })
    }

    /// However many people it has, it stops at the edge of its land.
    @Test func aTownIsAsBigAsItsLand() {
        let map = Self.town(.west, lots: LandBeyond.lots(people: .max)).after
        #expect(Self.built(map).keys.allSatisfy { $0 % map.width < 120 && (100..<200).contains($0 / map.width) })
        #expect(LandBeyond.lots(people: 0) > 0)
    }

    /// Whatever crosses the border does so in the same place on both sides of it.
    @Test(arguments: Side.allCases) func whatRunsOffTheCityRunsOnToTheTown(side: Side) {
        let map = Self.town(side, lots: 30, crossings: Self.crossings).after
        for (along, what) in Self.crossings {
            let state = switch side {
            case .north: map[120 + along, 99]
            case .south: map[120 + along, 200]
            case .west: map[119, 100 + along]
            case .east: map[240, 100 + along]
            }
            #expect(what.contains(.road) ? state.isRoad : what.contains(.rail) ? state.isRail : state.hasPowerLine)
        }
    }
}
