/// The ticker's headlines, which come from the game's text: flavour lines for when nothing is
/// happening, tips, milestones, and lines for what the city is going through. `{city}`, `{year}`,
/// `{mayor}`, and `{count}` are filled in when shown.
public struct Headlines: Sendable {
    public static let populationMilestones = [500, 1_000, 2_000, 5_000, 10_000, 20_000, 50_000, 100_000, 250_000, 500_000]

    /// The mayor ratings that are news to reach, on the way up above zero and on the way down below it,
    /// and the set of lines for each.
    public static let ratingSets = [
        25: "ratingUp25", 50: "ratingUp50", 75: "ratingUp75", -25: "ratingDown25", -50: "ratingDown50", -75: "ratingDown75",
    ]

    /// What the sets of lines are called in the game's table, and so in a mod's.
    static let setNames = Set(["flavour", "populationMilestone", "newYear", "tip"] + ratingSets.values + HeadlineOccasion.allCases.map(\.rawValue))

    /// The sets that warn of a disaster, which are always told, whatever a mod silences.
    public static let hintNames = Set(Disaster.allCases.map { HeadlineOccasion.signs(of: $0).rawValue })

    public var flavour: [String]
    public var populationMilestone: [String]
    public var newYear: [String]
    /// The lines for each of the ratings in `ratingSets`.
    public var rating: [Int: [String]]
    /// The lines for each occasion the game's code finds. One with no lines is never news.
    public var reactive: [HeadlineOccasion: [String]]
    /// The lines for everything that goes by a trigger, the game's and mods'.
    public var news: [CityNewsLines]
    public var pace: TickerPace
    /// Running stories, each told from its first line to its last.
    public var stories: [[String]]
    /// How the game works, a line at a time.
    public var tips: [String]

    public init(
        flavour: [String], populationMilestone: [String], newYear: [String], rating: [Int: [String]] = [:], reactive: [HeadlineOccasion: [String]], news: [CityNewsLines] = [],
        stories: [[String]] = [], tips: [String] = [], pace: TickerPace = TickerPace()
    ) {
        self.flavour = flavour
        self.populationMilestone = populationMilestone
        self.newYear = newYear
        self.rating = rating
        self.reactive = reactive
        self.news = news
        self.stories = stories.filter { !$0.isEmpty }
        self.tips = tips
        self.pace = pace
    }
}

/// News that goes by a trigger, the game's or a mod's: its lines, and what has to be so of the city for one to be told.
public struct CityNewsLines: Hashable, Sendable {
    /// How many headlines go by before it can be news again, unless it says.
    public static let usualRest = 12

    public var trigger: NewsTrigger
    public var lines: [String]

    public init(trigger: NewsTrigger, lines: [String]) { (self.trigger, self.lines) = (trigger, lines) }
}

/// When a set of lines is news: when the city is as every one of its conditions says.
public struct NewsTrigger: Hashable, Sendable {
    public struct Condition: Hashable, Sendable {
        var condition: CityCondition
        var limit: ConditionLimit
    }

    public internal(set) var id: String
    var conditions: [Condition]
    /// How many headlines go by before it can be news again.
    var rest = CityNewsLines.usualRest

    /// A region's city may know nothing of a public service the player's own mods tell news of.
    func holds(in city: CitySimulation) -> Bool {
        conditions.allSatisfy { $0.condition.isKnown(to: city.definitions) && $0.limit.isMet(by: city.standing(on: $0.condition)) }
    }
}

extension NewsTrigger {
    /// When the game's own sets are news, which `common/ticker.xml` says too.
    static let games: [NewsTrigger] = [
        NewsTrigger(.highTaxes, when(.taxRate, .above(11))),
        NewsTrigger(.lowTaxes, when(.taxRate, .below(5)), withPeople),
        NewsTrigger(.housingShortage, when(.residentialDemand, .above(CityDemand.residentialLimit / 2)), withPeople),
        NewsTrigger(.emptyHomes, when(.residentialDemand, .below(-CityDemand.residentialLimit / 2))),
        NewsTrigger(.shopsWanted, when(.commercialDemand, .above(CityDemand.businessLimit / 2)), withPeople),
        NewsTrigger(.jobsWanted, when(.industrialDemand, .above(CityDemand.businessLimit / 2)), withPeople),
        NewsTrigger(.inTheRed, when(.funds, .below(0))),
        NewsTrigger(.fundsLow, when(.funds, .above(-1)), when(.funds, .below(1_000))),
        NewsTrigger(.fullTreasury, when(.funds, .above(100_000))),
        NewsTrigger(.heavyTraffic, when(.traffic, .above(60))),
        NewsTrigger(.unpowered, when(.unpowered, .above(0)), withPeople),
        NewsTrigger(.nuclearPower, when(.nuclearPlants, .above(0))),
        NewsTrigger(.fireStation, when(.fireStations, .above(0))),
        NewsTrigger(.policeStation, when(.policeStations, .above(0))),
        NewsTrigger(.emptyCity, when(.population, .below(1))),
        NewsTrigger(.likedMayor, when(.mayorRating, .above(25)), withPeople),
        NewsTrigger(.dislikedMayor, when(.mayorRating, .below(-25)), withPeople),
        NewsTrigger(.winter, when(.month, .among([12, 1, 2]))),
        NewsTrigger(.summer, when(.month, .among([6, 7, 8]))),
    ]

    // What people want isn't news in a city with nobody in it, however high its demand.
    private static let withPeople = when(.population, .above(0))

    private init(_ occasion: HeadlineOccasion, _ conditions: Condition...) { self.init(id: occasion.rawValue, conditions: conditions) }

    private static func when(_ condition: CityCondition, _ limit: ConditionLimit) -> Condition { Condition(condition: condition, limit: limit) }
}

/// How the ticker shares its headlines out. A mod can change it.
public struct TickerPace: Hashable, Sendable {
    /// Every so many headlines, one tells the next line of a running story.
    var stories = 6
    /// Every so many headlines, one is a tip: oftener before anyone lives here, when there's a
    /// city to start and little news of it.
    var tips = 9
    var tipsInEmptyCity = 3
    /// Of the headlines left, how many in a hundred are flavour whatever the city is going through.
    var flavour = 50
    /// Every so many headlines in a region, one is FNN's, when nothing has happened there.
    var fnn = 5

    public init() {}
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
    case fireSigns
    case floodSigns
    case earthquakeSigns
    case meltdownSigns
    case planeCrashSigns
    case shipwreckSigns
    case tornadoSigns
    case monsterSigns
    case policeStation
    case emptyCity
    case likedMayor
    case dislikedMayor
    case winter
    case summer

    /// The ones only the game's code can find, by looking over the map or at what's coming. The rest
    /// go by a trigger, `NewsTrigger.games`, as a mod's news does, and mods can change it.
    public static let found = Set([.firesOutOfReach, .fireFundingCut, .homesByWoods] + Disaster.allCases.map(signs))

    /// The occasion that hints at a disaster before it strikes.
    static func signs(of disaster: Disaster) -> HeadlineOccasion {
        switch disaster {
        case .fire: .fireSigns
        case .flood: .floodSigns
        case .earthquake: .earthquakeSigns
        case .meltdown: .meltdownSigns
        case .planeCrash: .planeCrashSigns
        case .shipwreck: .shipwreckSigns
        case .tornado: .tornadoSigns
        case .monster: .monsterSigns
        }
    }

    /// How many headlines go by before it can be news again. Fires, floods, earthquakes, and
    /// tornadoes strike by pure chance, so their signs are mostly false alarms, and kept rare.
    var rest: Int { [.fireSigns, .floodSigns, .earthquakeSigns, .tornadoSigns].contains(self) ? 60 : CityNewsLines.usualRest }

    /// Whether the city is in this state.
    public func holds(in city: CitySimulation) -> Bool {
        switch self {
        // Fire risk, hinted at ahead of a fire, as Tony Bark asked after SimCity 3000.
        case .firesOutOfReach: FireRisk.zonesOutOfReach(city)
        case .fireFundingCut: FireRisk.fundingIsCut(city)
        case .homesByWoods: FireRisk.homesAgainstWoods(city)
        case .fireSigns: DisasterRisk.threatens(.fire, city)
        case .floodSigns: DisasterRisk.threatens(.flood, city)
        case .earthquakeSigns: DisasterRisk.threatens(.earthquake, city)
        case .meltdownSigns: DisasterRisk.threatens(.meltdown, city)
        case .planeCrashSigns: DisasterRisk.threatens(.planeCrash, city)
        case .shipwreckSigns: DisasterRisk.threatens(.shipwreck, city)
        case .tornadoSigns: DisasterRisk.threatens(.tornado, city)
        case .monsterSigns: DisasterRisk.threatens(.monster, city)
        default: NewsTrigger.games.first { $0.id == rawValue }?.holds(in: city) ?? false
        }
    }
}

/// What the ticker hints at before it strikes: the disasters chance could bring the city as it
/// stands, and those a challenge has dated. It only reads the city, so a hint changes nothing.
enum DisasterRisk {
    /// How long before its date a challenge's disaster is hinted at: half a year, time for a hint
    /// to cross the screen at the fast speed.
    static let stepsAhead = 6 * CityCalendar.stepsPerMonth

    /// Whether chance could bring a disaster on the city as it stands. An empty city isn't news.
    static func threatens(_ disaster: Disaster, _ city: CitySimulation) -> Bool {
        guard city.randomDisasters.contains(disaster), city.census.cityPopulation > 0 else { return false }
        return switch disaster {
        case .fire, .earthquake, .tornado: true
        case .flood: hasShore(city.map)
        case .meltdown: city.power.nuclearPlants > 0
        case .planeCrash: city.vehicles.plane != nil
        case .shipwreck: city.vehicles.ship != nil
        case .monster: city.maps.pollutionAverage > CitySimulation.monsterPollution
        }
    }

    /// The disasters the city's challenge has coming soon, the soonest first.
    static func dated(in city: CitySimulation) -> [Disaster] {
        guard let challenge = city.challenge else { return [] }
        return challenge.events.prefix { $0.step <= city.tickCount + stepsAhead }.map(\.disaster)
    }

    private static func hasShore(_ map: TileMap) -> Bool {
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].kind == .water {
                if Sides.steps.contains(where: { map.contains(x + $0.dx, y + $0.dy) && map[x + $0.dx, y + $0.dy].kind != .water }) { return true }
            }
        }
        return false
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
