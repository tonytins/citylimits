import Testing

@testable import CityLimitsCore

/// The same scripted city, run in the C# build (legacy/csharp) and here, year by year, with no upkeep
/// for power plants and venues and no cash for growing, which came after it. It has no
/// airport or seaport; `scriptedPort` adds both, so aircraft and ships fly and sail too.
struct SimulationParityTests {
    /// A 64 by 64 town: a coal plant on a road, two more roads, rail, zones of each kind, two
    /// stations, a park, and a line, on grass with a strip of water and a wood. With `fullSize`,
    /// it's in the corner of a 120 by 100 map, the size a city file holds.
    static func scriptedTown(nuclear: Bool = false, definitions: CityDefinitions = .base, fullSize: Bool = false) -> CitySimulation {
        let (width, height) = fullSize ? (TileMap.defaultWidth, TileMap.defaultHeight) : (64, 64)
        var terrain = Array(repeating: TileKind.grass, count: width * height)
        for y in 40..<44 { for x in 0..<width { terrain[y * width + x] = .water } }
        for y in 50..<60 { for x in 40..<60 { terrain[y * width + x] = .trees } }
        let city = CitySimulation(map: TileMap(width: width, height: height, terrain: terrain), seed: 2000, funds: 100_000, definitions: definitions)
        func drag(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) {
            var stroke = BuildStroke(action, x1, y1)
            stroke.drag(to: x2, y2)
            city.builder.apply(stroke)
        }
        city.builder.apply(nuclear ? .nuclearPowerPlant : .coalPowerPlant, 3, 7)
        drag(.road, 2, 10, 61, 10)
        drag(.road, 2, 20, 61, 20)
        drag(.road, 30, 2, 30, 62)
        drag(.rail, 2, 30, 61, 30)
        for x in stride(from: 8, through: 56, by: 3) where ![29, 30, 31].contains(x) {
            city.builder.apply(.zoneResidential, x, 8)
            city.builder.apply(.zoneResidential, x, 22)
        }
        for x in stride(from: 8, through: 56, by: 6) where ![29, 30, 31, 32].contains(x) {
            city.builder.apply(.zoneCommercial, x, 12)
            city.builder.apply(.zoneIndustrial, x, 18)
            city.builder.apply(.zoneIndustrial, x, 32)
        }
        city.builder.apply(.fireStation, 33, 12)
        city.builder.apply(.policeStation, 27, 12)
        drag(.park, 33, 25, 40, 26)
        drag(.powerLine, 7, 3, 12, 3)
        return city
    }

    static func hash(_ map: TileMap) -> UInt64 {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for y in 0..<map.height {
            for x in 0..<map.width {
                let s = map[x, y]
                for value in [s.kind.rawValue, s.use.rawValue, s.development, s.zonePart, s.valueClass, s.house, s.powered ? 1 : 0] {
                    hash = (hash ^ UInt64(UInt32(value))) &* 1_099_511_628_211
                }
            }
        }
        return hash
    }

    // Year, funds, population, residential, commercial, and industrial demand, and the map's hash.
    static let expected: [(Int, Int, Int, Int, Int, Int, UInt64)] = [
        (0, 87560, 0, 0, 0, 0, 0xE3A9_C374_0179_FE1D),
        (1, 87554, 1020, 511, -1255, 1500, 0x1BA9_6A6E_CA9B_BB06),
        (2, 87244, 3380, 891, 425, 958, 0xEE6A_0C8B_59A2_EC7C),
        (3, 87025, 7320, 753, 1373, 1500, 0x83D9_F83C_E7AA_47E2),
        (4, 86926, 10000, 387, 1273, 1454, 0xDA44_AB69_0C1D_54A0),
        (5, 86958, 13320, 1919, 685, 1500, 0x8144_B089_750A_8FF8),
        (6, 87058, 16800, 694, 1500, 1500, 0x97D0_0A0A_7F26_E812),
    ]

    @Test func aTownGrowsAsItDoesInTheCSharpBuild() {
        let city = Self.scriptedTown(definitions: .base.withoutUpkeep.withoutGrowthCash)
        for (year, funds, population, residential, commercial, industrial, hash) in Self.expected {
            if year > 0 { city.run(steps: CityCalendar.stepsPerYear) }
            #expect(city.treasury.funds == funds, "funds in year \(year)")
            #expect(city.census.cityPopulation == population, "population in year \(year)")
            #expect(city.demand.residential == residential, "residential demand in year \(year)")
            #expect(city.demand.commercial == commercial, "commercial demand in year \(year)")
            #expect(city.demand.industrial == industrial, "industrial demand in year \(year)")
            #expect(Self.hash(city.map) == hash, "the map in year \(year)")
        }
    }

    // After three years: each disaster struck in turn (whether it struck, the map, and the fires,
    // floods, and radiation), then a year on.
    @Test(arguments: [false, true])
    func disastersStrikeAsTheyDoInTheCSharpBuild(nuclear: Bool) {
        let city = Self.scriptedTown(nuclear: nuclear, definitions: .base.withoutUpkeep.withoutGrowthCash)
        city.run(steps: 3 * CityCalendar.stepsPerYear)
        #expect(city.census.cityPopulation == (nuclear ? 6220 : 7320))

        let struck: [(Disaster, Bool, UInt64, Int, Int, Int)] = nuclear
            ? [(.earthquake, true, 0x08DF_CE10_2E5C_9E47, 15, 0, 0), (.fire, true, 0xA88C_0478_5B5F_D0C8, 16, 0, 0),
               (.flood, true, 0xA88C_0478_5B5F_D0C8, 16, 1, 0), (.meltdown, true, 0x2113_650C_970D_31D0, 43, 1, 82)]
            : [(.earthquake, true, 0x0C86_0EFA_8D4E_5194, 22, 0, 0), (.fire, true, 0x3B67_846F_B4D4_0093, 23, 0, 0),
               (.flood, true, 0x3B67_846F_B4D4_0093, 23, 1, 0), (.meltdown, false, 0x3B67_846F_B4D4_0093, 23, 1, 0)]
        for (disaster, strikes, hash, fires, floods, radiation) in struck {
            #expect(city.strike(disaster) == strikes, "\(disaster)")
            #expect(Self.hash(city.map) == hash, "the map after \(disaster)")
            #expect(city.hazards.fires.count == fires, "fires after \(disaster)")
            #expect(city.hazards.floods.count == floods, "floods after \(disaster)")
            #expect(city.hazards.radiation.count == radiation, "radiation after \(disaster)")
        }

        city.run(steps: CityCalendar.stepsPerYear)
        // The C# build's nuclear town has a tornado at step 2751.
        #expect(city.treasury.funds == (nuclear ? 84928 : 86926))
        #expect(city.census.cityPopulation == (nuclear ? 3220 : 6880))
        #expect(Self.hash(city.map) == (nuclear ? 0x6929_F387_C18A_EABA : 0xA0F9_B271_7BA1_BCD9))
        #expect(city.hazards.fires.count == (nuclear ? 13 : 40))
        #expect(city.hazards.floods.count == (nuclear ? 21 : 14))
        #expect(city.hazards.radiation.count == (nuclear ? 80 : 0))
    }

    /// The town with a road along the water, a seaport and an airport on it, a power line to the
    /// east edge, and a road off it, so aircraft, ships, and neighbours all take part.
    static func scriptedPort(definitions: CityDefinitions = .base, fullSize: Bool = false, seaport: Bool = true) -> CitySimulation {
        let city = scriptedTown(definitions: definitions, fullSize: fullSize)
        for port in ["Seaport", "Airport"] { _ = city.unlock(port) }
        func drag(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) {
            var stroke = BuildStroke(action, x1, y1)
            stroke.drag(to: x2, y2)
            city.builder.apply(stroke)
        }
        drag(.road, 2, 35, 61, 35)
        if seaport { city.builder.apply(.seaport, 10, 37) }
        city.builder.apply(.airport, 12, 47)
        drag(.road, 17, 48, 29, 48)
        drag(.powerLine, 58, 12, 63, 12)
        drag(.road, 61, 20, 63, 20)
        return city
    }

    // Year, funds, population, the map's hash, the fires, and whether the plane, the helicopter,
    // and the ship are about.
    typealias Port = (year: Int, funds: Int, population: Int, hash: UInt64, fires: Int, plane: Bool, helicopter: Bool, ship: Bool)

    /// The town with an airport is as the C# build made it. Ships have found their way since 0.9.908
    /// (`ShipTests`), where the C# build's roll for each turn, so the town with a ship is as this build
    /// makes it, to show when that changes.
    @Test(arguments: [true, false])
    func aPortTownRunsAsItDid(flies: Bool) {
        let expected: [Port] = flies ? [
            (0, 76790, 0, 0xE6A1_1D6D_14FB_0C0F, 0, false, false, false),
            (1, 76783, 3060, 0xB81E_4ABA_CF9D_556C, 31, true, true, false),
            (2, 76464, 5960, 0x4187_61DE_746A_F43C, 12, true, false, false),
            (3, 76297, 9960, 0x5096_8E59_242C_5E90, 8, true, false, false),
            (4, 76247, 10820, 0xD0BE_909D_1455_5ACF, 5, true, false, false),
            (5, 76301, 12320, 0x738F_4657_0CCE_1DDE, 2, true, false, false),
            (6, 76337, 15160, 0x49F5_F46E_3AB2_3AC0, 1, true, false, false),
            (7, 76463, 14040, 0xD3B7_FDAA_351B_D5F8, 0, true, false, false),
            (8, 76595, 17740, 0x6519_40A1_BFC5_4DC6, 0, true, false, false),
        ] : [
            (0, 73786, 0, 0x8D7C_ACD7_C983_2D47, 0, false, false, false),
            (1, 73779, 640, 0x5104_AE84_7304_87CE, 0, false, false, true),
            (2, 73426, 4540, 0xF502_0EAD_7DEF_9F2F, 0, false, false, true),
            (3, 73175, 6380, 0xD22A_A190_2D65_149F, 0, false, false, true),
            (4, 73036, 8280, 0x79B0_25A4_7FB2_3453, 0, false, false, true),
            (5, 72943, 12420, 0x8AF0_5856_A9D0_1EC7, 0, false, false, true),
            (6, 72951, 12280, 0xF3D2_B919_31C7_716A, 0, false, false, true),
            (7, 72975, 16600, 0x9A02_BD79_2B37_01B5, 0, false, false, true),
            (8, 73056, 16980, 0xA2BE_6EAE_CA0C_157A, 0, false, false, true),
        ]
        let city = Self.scriptedPort(definitions: .base.withoutUpkeep.withoutGrowthCash, seaport: !flies)
        if !flies {
            var bridge = BuildStroke(.bulldoze, 30, 40)
            bridge.drag(to: 30, 43)
            city.builder.apply(bridge)
        }
        var crashes = 0
        city.onEvent = { if case .message(.planeCrashReported) = $0 { crashes += 1 } }
        for now in expected {
            if now.year > 0 { city.run(steps: CityCalendar.stepsPerYear) }
            #expect(city.treasury.funds == now.funds, "funds in year \(now.year)")
            #expect(city.census.cityPopulation == now.population, "population in year \(now.year)")
            #expect(Self.hash(city.map) == now.hash, "the map in year \(now.year)")
            #expect(city.hazards.fires.count == now.fires, "fires in year \(now.year)")
            #expect((city.vehicles.plane != nil, city.vehicles.helicopter != nil, city.vehicles.ship != nil) == (now.plane, now.helicopter, now.ship))
        }
        #expect(crashes == (flies ? 1 : 0))
    }
}

extension CityDefinitions {
    /// These with nothing paid for growing or for a good rating, as every version before 1.0.702 was.
    var withoutGrowthCash: CityDefinitions {
        var definitions = self
        definitions.economy.growthCash = []
        definitions.economy.grant = nil
        return definitions
    }
}
