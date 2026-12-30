/// What a kind of zone is, as data: its name, price, and how it grows. A mod can change it.
public struct ZoneSpec: Hashable, Sendable {
    public var id: String
    public var use: TileUse
    public var name: String
    /// What one 3 by 3 zone costs to lay.
    public var price: Int
    /// The population of the zone's building at each level, from level 1 up. The number of
    /// levels is fixed by the drawings; a mod can change the numbers.
    public var populations: [Int]
    /// How many land-value classes its buildings come in, fixed by the drawings.
    public var valueClasses: Int
    /// How many single houses grow on its outer tiles before its first building; 0 to build
    /// straight away.
    public var houses: Int
    /// The kinds of zone a trip from here looks for.
    public var tripsTo: [TileUse]
    /// For a zone type, the image its buildings are drawn from, in the grid
    /// `docs/modding/templates/zone-types` shows; nil to draw them as its core zone's.
    public var drawings: String?
    /// For a zone type, its button's icon; nil for its core zone's icon with a letter on it.
    public var icon: String?
    /// For a zone type, its icon while it's held; nil for `icon`.
    public var selectedIcon: String?
    /// What mods have the Query window say of it.
    public var notes = PlaceNotes()

    public init(
        id: String, use: TileUse, name: String, price: Int, populations: [Int], valueClasses: Int, houses: Int, tripsTo: [TileUse],
        drawings: String? = nil, icon: String? = nil, selectedIcon: String? = nil
    ) {
        self.id = id
        self.use = use
        self.name = name
        self.price = price
        self.populations = populations
        self.valueClasses = valueClasses
        self.houses = houses
        self.tripsTo = tripsTo
        self.drawings = drawings
        self.icon = icon
        self.selectedIcon = selectedIcon
    }

    public var levels: Int { populations.count }

    /// A zone's population, read from its centre and, with no building, the houses around it.
    public func population(on map: TileMap, centerX: Int, centerY: Int) -> Int {
        let center = map[centerX, centerY]
        if center.development > 0 {
            return populations[min(center.development, levels) - 1]
        }
        var houses = 0
        for dy in -1...1 {
            for dx in -1...1 where map.state(atOrDefault: centerX + dx, centerY + dy).hasHouse {
                houses += 1
            }
        }
        return houses
    }
}

/// What a kind of power plant is: its name, price, upkeep, and how many tiles it powers. The city's
/// plants pool their capacity, as in Micropolis.
public struct PlantSpec: Hashable, Sendable {
    public var id: String
    public var use: TileUse
    public var name: String
    public var price: Int
    /// What one costs each year, with power to spare or not. Micropolis' cost nothing.
    public var upkeep = 0
    public var capacity: Int
    public var notes = PlaceNotes()
}

/// What a kind of service building is: its name, price, upkeep, and how far it covers.
public struct ServiceSpec: Hashable, Sendable {
    /// A station's strength in Micropolis, as a percentage.
    public static let micropolisStrength = 100
    /// How many times Micropolis smooths a coverage map.
    public static let micropolisReach = 3

    public var id: String
    public var use: TileUse
    public var name: String
    public var price: Int
    /// What one station costs each year at full funding.
    public var upkeep: Int
    /// How strongly it covers its block, as a percentage of Micropolis' station.
    public var strength = ServiceSpec.micropolisStrength
    /// How many times its coverage spreads to the blocks around, each pass further and fainter.
    public var reach = ServiceSpec.micropolisReach
    public var notes = PlaceNotes()
}

/// A service the engine doesn't have, such as education, which a mod adds and some of its buildings
/// provide. They share its funding.
public struct PublicServiceSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    /// How many people a city has before its residents expect the service, or nil when they never do.
    public var expectedFrom: Int?
}

/// What a building provides of a public service, with a strength and a reach as a fire station's.
public struct ProvidedService: Hashable, Sendable {
    /// The public service's id.
    public var service: String
    public var strength = ServiceSpec.micropolisStrength
    public var reach = ServiceSpec.micropolisReach
}

/// Which of the city's maps an influence changes.
public enum InfluenceEffect: Hashable, Sendable {
    /// The land value, from 1 to 250 where something is built.
    case landValue
    /// The crime, from 0 to 250.
    case crime
    /// The pollution, from 0 to 255.
    case pollution
}

/// What a building does to the land around it: a strength at its 8 by 8 block, spreading and
/// fading to the blocks around once for each step of reach. Below zero it lowers the map.
public struct InfluenceSpec: Hashable, Sendable {
    public var effect: InfluenceEffect
    public var strength: Int
    public var reach: Int
}

/// What a stadium, seaport, or airport is: its name, price, upkeep, the demand it lets grow past a cap,
/// and the pollution each of its tiles gives off.
public struct FacilitySpec: Hashable, Sendable {
    public var id: String
    public var use: TileUse
    public var name: String
    public var price: Int
    /// What one costs each year, powered or not. Micropolis' cost nothing.
    public var upkeep = 0
    /// How big the demand it serves may grow before a city without one holds it at zero:
    /// residents for a stadium, industry for a seaport, and commerce for an airport.
    public var demandCap: Int
    public var pollution: Int
    /// What a powered one does to the land around it, each effect at most once.
    public var influences: [InfluenceSpec] = []
    public var notes = PlaceNotes()
}

/// A building the definitions add, over one the engine has: its name and price, what it earns or
/// costs, and what it does to the land around it. Mods can change the game's and add their own.
public struct BuildingSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    /// What it stands on, which never changes: the hospital, 3 by 3, which the city's own rules leave
    /// alone but for its power and repairs, or `smallBuilding`, 2 by 2, which is placed by dragging.
    public var standsOn = TileUse.hospital
    /// What placing one costs, or nil when it isn't for sale.
    public var price: Int?
    /// What one earns each year while it has power, or below zero what it costs, power or not.
    public var money = 0
    /// How many tiles one can power, as a power plant does, or 0 for one that makes none.
    public var power = 0
    /// What a powered one does to the land around it, each effect at most once.
    public var influences: [InfluenceSpec] = []
    /// The public service it's part of, or nil for none. What it costs and does goes by that
    /// service's funding.
    public var provides: ProvidedService?
    /// The deal that brings one to a city for free, or nil when nobody offers it.
    public var deal: DealSpec?
    /// The path of the image it's drawn with, on the map and on its button, or nil to look like what
    /// it stands on. It changes nothing in the city.
    public var drawing: String?
    public var notes = PlaceNotes()

    /// Whether it's there for the power it makes, and so belongs with the power plants.
    public var isPowerSource: Bool { power > 0 && provides == nil }

    /// Whether what it costs is part of keeping the power on, rather than a line of its own.
    var costsForPower: Bool { isPowerSource && money < 0 }
}

/// Someone's offer to put a building in a city at no cost. The mayor takes it by placing the
/// building, and it stands for as long as the building does.
public struct DealSpec: Hashable, Sendable {
    /// The id of the petitioner who offers it. When nobody has it, whoever has the petition's issue does.
    public var petitioner: String?
    /// What bulldozing the building costs beyond the bulldozer, for backing out.
    public var fee: Int
    /// What it does to the mayor's rating for as long as the building stands, at most 0, as residents mind some. They
    /// forgive it a little at a time once it's gone. Turning
    /// it down and backing out do nothing to it: those are between the mayor and whoever offered it.
    public var rating = 0
    /// When it's offered.
    public var petition: PetitionSpec
}

/// What the city's infrastructure costs, per tile, and what carries power besides lines.
public struct InfrastructureSpec: Hashable, Sendable {
    public var road: Int
    public var bridge: Int
    public var rail: Int
    public var tunnel: Int
    public var powerLine: Int
    public var underwaterPowerLine: Int
    public var park: Int
    /// What every ten tiles of park cost each year, since one costs less than a dollar.
    public var parkUpkeep = 0
    /// What the bulldozer costs for each tile, or each zone or building it knocks down.
    public var bulldozer: Int
    /// What a tool pays to clear a tile of trees or rubble before building there.
    public var clearing: Int
    /// Whether a road joins the buildings along it to the grid, without being powered itself.
    public var roadCarriesPower = false
    public var railCarriesPower = false
    /// What mods have the Query window say of each, by its id in spec files.
    public var notes: [String: PlaceNotes] = [:]
}

/// What a new city starts with, its money and tax rate, and who lends it more. A scenario sets its
/// own money.
public struct EconomySpec: Hashable, Sendable {
    public var startingFunds: Int
    /// In percent.
    public var taxRate: Int
    /// When residents ask for a tax cut, or nil when they never do. They don't while taxes are low.
    public var taxCut: PetitionSpec?
    /// Who lends the city money, three of them, in the order they're shown.
    public var lenders: [LenderSpec] = []
    /// What the city is paid for growing, the smallest first.
    public var growthCash: [GrowthCash] = []
    /// What a mayor the residents like is paid each year, or nil for nothing.
    public var grant: RatingGrant?
}

/// Money a city is paid as the year turns, when the mayor's rating never fell below `rating` in it.
public struct RatingGrant: Hashable, Sendable {
    public var rating: Int
    /// For every 1,000 people, as an ordinance's is.
    public var money: Int

    public init(rating: Int, money: Int) { (self.rating, self.money) = (rating, money) }

    public func yearlyMoney(population: Int) -> Int { max(0, population) * money / 1000 }
}

/// Money a city is paid once, the first time it has so many people.
public struct GrowthCash: Hashable, Sendable {
    public var people: Int
    public var money: Int

    public init(people: Int, money: Int) { (self.people, self.money) = (people, money) }
}

/// What an ordinance can change, each in its own units.
public enum OrdinanceEffect: Hashable, Sendable {
    /// Added to residential demand each time demand moves.
    case residentialDemand
    case commercialDemand
    case industrialDemand
    /// Added to crime everywhere, where police coverage takes it away.
    case crime
    /// The pollution industry gives off, in percent: -30 leaves 70%.
    case industrialPollution
    /// The chance of a fire breaking out by itself, in percent: -50 halves it.
    case fires
    /// What the power plants can power, in percent: 15 makes it 115%.
    case powerCapacity
    /// The traffic each trip leaves, in percent: -10 leaves 90%.
    case traffic

    /// Whether more of it does a city good, as demand and power do.
    public var isGood: Bool {
        switch self {
        case .residentialDemand, .commercialDemand, .industrialDemand, .powerCapacity: true
        case .crime, .industrialPollution, .fires, .traffic: false
        }
    }
}

/// The group an ordinance is shown in.
public enum OrdinanceCategory: String, CaseIterable, Sendable {
    case money
    case safety
    case environment
    case business
    case other
}

/// What in a city can have its residents ask for an ordinance, or an advisor speak up.
public enum CityCondition: Hashable, Sendable {
    /// The power plants can't power everything.
    case brownout
    /// The average crime.
    case crime
    /// The average pollution.
    case pollution
    /// The tiles on fire.
    case fires
    /// The city spent more than it made last year, or couldn't pay for its services.
    case budgetTrouble
    /// This year looks too short to meet the payments on the city's loans.
    case loanTrouble
    case residentialDemand
    case commercialDemand
    case industrialDemand
    case taxRate
    case population
    /// The average traffic, which jams from about 60.
    case traffic
    /// The share of its upkeep a service was paid, in percent.
    case roadFunding
    case fireFunding
    case policeFunding
    /// The city's money, below zero when it owes some.
    case funds
    /// The month, from 1 to 12.
    case month
    case powerPlants
    case nuclearPlants
    case fireStations
    case policeStations
    /// The buildings with no power.
    case unpowered
    /// What residents think of the mayor, below zero when they'd rather have another.
    case mayorRating
    /// The city has grown until nobody moves in without a stadium, no shop opens without an airport, or no factory
    /// comes without a seaport.
    case needsStadium
    case needsAirport
    case needsSeaport
    /// The share of residents a public service reaches, by its id, in percent.
    case cover(String)

    /// Whether it's only so or not, and has no number.
    public var isYesOrNo: Bool { range == nil }

    /// The numbers it can be held to, or nil when it's only so or not.
    var range: ClosedRange<Int>? {
        switch self {
        case .brownout, .budgetTrouble, .loanTrouble, .needsStadium, .needsAirport, .needsSeaport: nil
        case .crime: 0...CityMaps.mostCrime
        case .pollution: 0...CityMaps.mostPollution
        case .fires: 0...SpecFormat.maxPetitionFires
        case .residentialDemand, .commercialDemand, .industrialDemand: -2000...2000
        case .taxRate: 0...CityBudget.maxTaxRate
        case .population: 0...SpecFormat.maxPetitionPopulation
        case .traffic: 0...SpecFormat.maxTrafficAverage
        case .roadFunding, .fireFunding, .policeFunding: 0...CityBudget.fullFunding
        case .cover: 0...100
        case .funds: -SpecFormat.maxConditionFunds...SpecFormat.maxConditionFunds
        case .month: 1...12
        case .powerPlants, .nuclearPlants, .fireStations, .policeStations, .unpowered: 0...SpecFormat.maxConditionBuildings
        case .mayorRating: MayorRating.range
        }
    }
}

extension CityCondition: RawRepresentable, CaseIterable {
    /// Every one but the public services', which mods make.
    public static let allCases: [CityCondition] = [
        .brownout, .crime, .pollution, .fires, .budgetTrouble, .loanTrouble, .residentialDemand, .commercialDemand, .industrialDemand,
        .taxRate, .population, .traffic, .roadFunding, .fireFunding, .policeFunding, .funds, .month, .powerPlants, .nuclearPlants,
        .fireStations, .policeStations, .unpowered, .mayorRating, .needsStadium, .needsAirport, .needsSeaport,
    ]

    // What comes before the service's id.
    private static let coverPrefix = "cover:"
    /// The names to choose from, for telling a modder.
    static let names = allCases.map(\.rawValue) + ["\(coverPrefix)<public service>"]

    /// Its name in spec files, such as `crime` or `cover:education`.
    public var rawValue: String {
        if case .cover(let service) = self { Self.coverPrefix + service } else { "\(self)" }
    }

    public init?(rawValue: String) {
        if rawValue.hasPrefix(Self.coverPrefix) {
            let service = String(rawValue.dropFirst(Self.coverPrefix.count))
            guard SpecFormat.isValidPublicServiceId(service) else { return nil }
            self = .cover(service)
            return
        }
        guard let condition = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = condition
    }

    /// Whether it means something to a city that runs on these definitions.
    public func isKnown(to definitions: CityDefinitions) -> Bool {
        if case .cover(let service) = self { definitions.publicService(service) != nil } else { true }
    }
}

/// How far a condition has to go to count.
public enum ConditionLimit: Hashable, Sendable {
    /// For a condition that's only so or not.
    case isSo
    case above(Int)
    case below(Int)
    /// Any of these, as three months are winter.
    case among([Int])

    /// Whether a city whose condition stands at `value` meets it. One that's only so or not is 1 or 0.
    func isMet(by value: Int) -> Bool {
        switch self {
        case .isSo: value != 0
        case .above(let limit): value > limit
        case .below(let limit): value < limit
        case .among(let numbers): numbers.contains(value)
        }
    }
}

/// When a city's residents ask for an ordinance it doesn't have, or a tax cut.
public struct PetitionSpec: Hashable, Sendable {
    public static let priorities = 1...100
    public static let usualPriority = 50

    public var condition: CityCondition
    public var limit: ConditionLimit = .isSo
    /// Of the petitions a city could bring, it brings the one with the highest.
    public var priority = usualPriority
    /// What the news says when they ask, with `{city}` for the city's name and `{mayor}` for its mayor,
    /// or nil for the game's own words.
    public var headline: String?

    public func headline(in city: String, mayor: String) -> String? {
        headline?.replacing("{mayor}", with: mayor).replacing("{city}", with: city)
    }
}

/// The levels a mayor can take an ordinance at. Its own numbers are the first, and the only ones
/// it has in a version that doesn't know levels.
public struct OrdinanceLevels: Hashable, Sendable {
    /// What the first level is called.
    public var base: String
    /// The levels after it, one at least.
    public var others: [OrdinanceLevel]
}

/// A level of an ordinance after its first.
public struct OrdinanceLevel: Hashable, Sendable {
    public var id: String
    public var name: String
    /// What it earns or costs instead, or nil for what the ordinance does.
    public var money: Int?
    /// All it does instead, or nil for what the ordinance does.
    public var effects: [OrdinanceEffect: Int]?
}

/// A city ordinance, after SimCity 3000's: a rule the player enacts or repeals at any time, which
/// earns or costs money each year by population and nudges the city. Mods can change the game's
/// and add their own.
public struct OrdinanceSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    /// What it earns each year for every 1,000 people, or below zero what it costs.
    public var money: Int
    public var effects: [OrdinanceEffect: Int]
    public var category: OrdinanceCategory = .other
    /// What it does, in a line, if whoever made it says.
    public var description: String?
    /// When residents ask for it, or nil when they never do.
    public var petition: PetitionSpec?
    /// The levels it can be taken at, or nil when it's only on or off.
    public var levels: OrdinanceLevels?

    /// This with the money and effects of one of its levels, or as it is for a level it doesn't have.
    func at(level id: String?) -> OrdinanceSpec {
        guard let level = levels?.others.first(where: { $0.id == id }) else { return self }
        var spec = self
        if let money = level.money { spec.money = money }
        if let effects = level.effects { spec.effects = effects }
        return spec
    }

    public func amount(of effect: OrdinanceEffect) -> Int { effects[effect] ?? 0 }

    /// What it earns, or costs below zero, in a year for a city of this size.
    public func yearlyMoney(population: Int) -> Int { max(0, population) * money / 1000 }
}

/// A mod a city's definitions were made with.
public struct AppliedMod: Hashable, Sendable {
    public var id: String
    public var name: String
    public var version: String?
    /// Who made it, if the mod says.
    public var author: String?
    /// What it adds to the game and the mods before it. None in a region's rules from before 1.0.500.
    public var added = ModAdditions()
    /// Its script, as its file has it. The core only carries it, and `citylimits-scripts` runs it. A
    /// player's copy of a region's rules has none.
    public var script: String?
    /// The other files of its script, by the names it asks for them by.
    public var scriptParts: [String: String] = [:]
    /// What each of its settings is, by its id, as the player has picked.
    public var settings: [String: String] = [:]
}
