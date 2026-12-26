import Testing

@testable import CityLimitsCore

struct TerrainSettingsTests {
    // Seed 9 is an island when nothing is chosen.
    private static let seeds: [Int32] = [1, 9, 2000, 4242, -7]

    private func land(_ seed: Int32, _ settings: TerrainSettings, width: Int = 120, height: Int = 100) -> [TileKind] {
        let map = TerrainGenerator.generate(seed: seed, settings: settings, width: width, height: height)
        return (0..<height).flatMap { y in (0..<width).map { x in map[x, y].kind } }
    }

    private func water(_ land: [TileKind]) -> Set<Int> { Set(land.indices.filter { land[$0] == .water }) }

    private func edge(_ side: Side) -> [Int] {
        switch side {
        case .north: (0..<120).map { $0 }
        case .south: (0..<120).map { 99 * 120 + $0 }
        case .west: (0..<100).map { $0 * 120 }
        case .east: (0..<100).map { $0 * 120 + 119 }
        }
    }

    @Test(arguments: seeds, Side.allCases)
    func aSideThatsSeaIsWaterAllAlongAndChangesNoOther(seed: Int32, side: Side) {
        let plain = water(land(seed, TerrainSettings(middle: .plain, water: 0)))
        #expect(plain.isEmpty)
        let coast = water(land(seed, TerrainSettings(sea: [side], middle: .plain, water: 0)))
        #expect(coast.isSuperset(of: edge(side)))
        #expect(coast.isDisjoint(with: edge(side.opposite)))
        // The sea is what each side adds, whatever else is chosen.
        let both = water(land(seed, TerrainSettings(sea: [side, side.opposite], middle: .plain, water: 0)))
        #expect(both == coast.union(water(land(seed, TerrainSettings(sea: [side.opposite], middle: .plain, water: 0)))))
    }

    @Test(arguments: seeds)
    func theMiddleIsWhatWasChosen(seed: Int32) {
        for amount in [0, 50, 100] {
            let plain = water(land(seed, TerrainSettings(middle: .plain, water: amount)))
            let river = water(land(seed, TerrainSettings(middle: .river, water: amount)))
            let lake = water(land(seed, TerrainSettings(middle: .lake, water: amount)))
            #expect(river.isStrictSuperset(of: plain) && lake.isStrictSuperset(of: plain))
            #expect(lake.contains(50 * 120 + 60))
            // A river runs off the map, and more than once.
            #expect(Side.allCases.contains { !river.isDisjoint(with: edge($0)) })
        }
    }

    @Test(arguments: seeds, TerrainSettings.Middle.allCases)
    func moreWaterAddsToWhatsThere(seed: Int32, middle: TerrainSettings.Middle) {
        // An island is all sea and has no amount of it.
        guard middle != .any || seed != 9 else { return }
        let amounts = [0, 25, 50, 75, 100].map { water(land(seed, TerrainSettings(middle: middle, water: $0))).count }
        #expect(amounts == amounts.sorted() && amounts[0] < amounts[4])
    }

    @Test(arguments: seeds)
    func treesNeverMoveTheWater(seed: Int32) {
        let lands = [0, 50, 100].map { land(seed, TerrainSettings(sea: [.east], trees: $0)) }
        let trees = lands.map { land in land.count { $0 == .trees } }
        #expect(water(lands[0]) == water(lands[1]) && water(lands[1]) == water(lands[2]))
        #expect(trees[0] == 0 && trees[0] < trees[1] && trees[1] < trees[2])
    }

    @Test func anAmountIsKeptWithinWhatThereIs() {
        var settings = TerrainSettings(water: -1, trees: 1000)
        #expect(settings.water == 0 && settings.trees == 100)
        (settings.water, settings.trees) = (Int.max, Int.min)
        #expect(settings.water == 100 && settings.trees == 0)
    }

    @Test(arguments: [(1, 1), (3, 9), (16, 16), (16, 512), (512, 16), (240, 200)])
    func everySizeTakesEverySetting(size: (Int, Int)) {
        for middle in TerrainSettings.Middle.allCases {
            for amount in [0, 100] {
                let settings = TerrainSettings(sea: Set(Side.allCases), middle: middle, water: amount, trees: amount)
                #expect(land(5, settings, width: size.0, height: size.1) == land(5, settings, width: size.0, height: size.1))
            }
        }
    }
}
