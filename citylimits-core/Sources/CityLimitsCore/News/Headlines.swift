/// The ticker's headlines, which come from the game's text: flavour lines for when nothing is
/// happening, milestones, and lines for what the city is going through. `{city}`, `{year}`, and
/// `{count}` are filled in when shown.
public struct Headlines: Sendable {
    public static let populationMilestones = [500, 1_000, 2_000, 5_000, 10_000, 20_000, 50_000, 100_000, 250_000, 500_000]

    public var flavour: [String]
    public var populationMilestone: String
    public var newYear: String
    /// The lines for each occasion. One with no lines is never news.
    public var reactive: [HeadlineOccasion: [String]]
    /// Running stories, each told from its first line to its last.
    public var stories: [[String]]

    public init(
        flavour: [String], populationMilestone: String, newYear: String, reactive: [HeadlineOccasion: [String]], stories: [[String]] = []
    ) {
        self.flavour = flavour
        self.populationMilestone = populationMilestone
        self.newYear = newYear
        self.reactive = reactive
        self.stories = stories.filter { !$0.isEmpty }
    }
}

/// A state the city can be in that earns it headlines. Its raw value names its lines in the
/// game's text.
public enum HeadlineOccasion: String, CaseIterable, Sendable {
    case highTaxes
    case lowTaxes
    case housingShortage
    case emptyHomes
    case shopsWanted
    case jobsWanted
    case inTheRed
    case fundsLow
    case fullTreasury
    case heavyTraffic
    case unpowered
    case nuclearPower
    case fireStation
    case firesOutOfReach
    case fireFundingCut
    case homesByWoods
    case policeStation
    case emptyCity
    case winter
    case summer

    /// Whether its lines are about people who want something, which a city with nobody in it can't
    /// report, however high its demand.
    var isAboutResidents: Bool { [.housingShortage, .shopsWanted, .jobsWanted].contains(self) }

    /// Whether the city is in this state.
    public func holds(in city: CitySimulation) -> Bool {
        switch self {
        case .highTaxes: city.budget.taxRate >= 12
        case .lowTaxes: city.budget.taxRate <= 4 && city.census.cityPopulation > 0
        case .housingShortage: city.demand.residential > CityDemand.residentialLimit / 2
        case .emptyHomes: city.demand.residential < -CityDemand.residentialLimit / 2
        case .shopsWanted: city.demand.commercial > CityDemand.businessLimit / 2
        case .jobsWanted: city.demand.industrial > CityDemand.businessLimit / 2
        case .inTheRed: city.treasury.funds < 0
        case .fundsLow: (0..<1_000).contains(city.treasury.funds)
        case .fullTreasury: city.treasury.funds > 100_000
        case .heavyTraffic: city.traffic.average > 60 || city.traffic.busiest >= 192
        case .unpowered: city.power.unpoweredBuildings > 0 && city.census.cityPopulation > 0
        case .nuclearPower: city.power.nuclearPlants > 0
        case .fireStation: city.services.fireStations > 0
        // Fire risk, hinted at ahead of a fire, as Tony Bark asked after SimCity 3000.
        case .firesOutOfReach: FireRisk.zonesOutOfReach(city)
        case .fireFundingCut: FireRisk.fundingIsCut(city)
        case .homesByWoods: FireRisk.homesAgainstWoods(city)
        case .policeStation: city.services.policeStations > 0
        case .emptyCity: city.census.cityPopulation == 0
        case .winter: [12, 1, 2].contains(city.date.month)
        case .summer: [6, 7, 8].contains(city.date.month)
        }
    }
}

/// Hints at fire risk before a fire, after SimCity 3000's advisers. They are news only in a city
/// with people, where fires can start on their own.
public enum FireRisk {
    /// Fire cover a zone needs before it counts as within reach.
    public static let reachingCover = 20
    /// The funding effect below which the fire service counts as cut.
    public static let fundingCut = 700
    /// Tiles of trees around a home that make it a worry.
    public static let woodsAround = 4
    private static let peopleBeforeFireIsNews = 20

    /// Whether more than half the zones are beyond a fire station's reach.
    public static func zonesOutOfReach(_ city: CitySimulation) -> Bool {
        guard isNews(city) else { return false }
        var (zones, unreached) = (0, 0)
        for y in 0..<city.map.height {
            for x in 0..<city.map.width where city.map[x, y].isZoneCenter {
                zones += 1
                if city.services.fireCoverage(x, y) < reachingCover { unreached += 1 }
            }
        }
        return unreached * 2 > zones
    }

    public static func fundingIsCut(_ city: CitySimulation) -> Bool {
        isNews(city) && city.budget.fireEffect < fundingCut
    }

    /// Whether a residential zone with people in it has woods close around it.
    public static func homesAgainstWoods(_ city: CitySimulation) -> Bool {
        guard isNews(city) else { return false }
        let residential = city.definitions.zone(.residential)
        for y in 0..<city.map.height {
            for x in 0..<city.map.width {
                let state = city.map[x, y]
                if state.use == .residential && state.isZoneCenter
                    && residential.population(on: city.map, centerX: x, centerY: y) > 0 && treesAround(city.map, x, y) >= woodsAround
                {
                    return true
                }
            }
        }
        return false
    }

    private static func isNews(_ city: CitySimulation) -> Bool {
        city.randomDisasters.contains(.fire) && city.census.cityPopulation > peopleBeforeFireIsNews
    }

    // The tiles of trees in the ring just outside a 3 by 3 zone.
    private static func treesAround(_ map: TileMap, _ x: Int, _ y: Int) -> Int {
        var trees = 0
        for dy in -2...2 {
            for dx in -2...2 where abs(dx) == 2 || abs(dy) == 2 {
                let state = map.state(atOrDefault: x + dx, y + dy)
                if state.use == .none && state.kind == .trees { trees += 1 }
            }
        }
        return trees
    }
}
