import Testing

@testable import CityLimitsCore

struct LandDraftTests {
    private func kinds(_ map: TileMap) -> [TileKind] { (0..<map.height).flatMap { y in (0..<map.width).map { x in map[x, y].kind } } }

    @Test func untouchedItIsTheSeedsLand() {
        let draft = LandDraft(seed: 2000)
        #expect(kinds(draft.map) == kinds(TerrainGenerator.generate(seed: 2000)) && !draft.isPainted)
    }

    @Test func paintStaysWhileTheLandUnderItChanges() {
        let draft = LandDraft(seed: 2000, settings: TerrainSettings(middle: .plain, water: 0, trees: 0))
        draft.paint(.water, from: (60, 50), to: (60, 50), size: 1)
        draft.paint(.trees, from: (62, 50), to: (62, 50), size: 1)
        draft.settings.middle = .lake
        #expect(draft.map[60, 50].kind == .water && draft.map[62, 50].kind == .trees && draft.map[64, 50].kind == .water)
        draft.seed = 5
        #expect(draft.map[62, 50].kind == .trees)
        draft.settings.middle = .plain
        #expect(kinds(draft.map).count { $0 != .grass } == 2)
    }

    @Test func paintThatChangedNothingIsKeptToo() {
        let draft = LandDraft(seed: 1, settings: TerrainSettings(middle: .lake, water: 0, trees: 0))
        draft.paint(.water, from: (40, 50), to: (80, 50), size: 1)
        draft.paint(.clear, from: (40, 20), to: (80, 20), size: 1)
        draft.settings.middle = .plain
        #expect((40...80).allSatisfy { draft.map[$0, 50].kind == .water })
        draft.settings = TerrainSettings(sea: Set(Side.allCases), middle: .lake, water: 100, trees: 100)
        #expect((40...80).allSatisfy { draft.map[$0, 20].kind == .grass })
    }

    @Test func startingAgainTakesThePaintOff() {
        let draft = LandDraft(seed: 2000)
        for seed in [Int32(2000), 7] {
            draft.paint(.water, from: (0, 0), to: (119, 99), size: 7)
            #expect(draft.isPainted)
            draft.startAgain(seed: seed)
            #expect(!draft.isPainted && kinds(draft.map) == kinds(TerrainGenerator.generate(seed: seed)))
        }
    }

    @Test func treesOnlyTakeToClearLandAndClearingTakesAnything() {
        let draft = LandDraft(seed: 1, settings: TerrainSettings(middle: .plain, water: 0, trees: 0))
        draft.paint(.water, from: (10, 10), to: (20, 10), size: 1)
        draft.paint(.trees, from: (10, 10), to: (20, 10), size: 3)
        #expect((10...20).allSatisfy { draft.map[$0, 10].kind == .water && draft.map[$0, 9].kind == .trees && draft.map[$0, 11].kind == .trees })
        draft.paint(.clear, from: (0, 10), to: (30, 10), size: 7)
        #expect(kinds(draft.map).allSatisfy { $0 == .grass })
    }

    @Test func aDragLeavesNoGapsAndMayRunOffTheMap() {
        let draft = LandDraft(seed: 1, settings: TerrainSettings(middle: .plain, water: 0, trees: 0))
        draft.paint(.water, from: (-5, 20), to: (Int.max, 20), size: 1)
        #expect((0..<120).allSatisfy { draft.map[$0, 20].kind == .water })
        draft.paint(.water, from: (Int.min, Int.min), to: (-50, -50), size: Int.max)
        #expect(draft.map.width == 120)
    }
}
