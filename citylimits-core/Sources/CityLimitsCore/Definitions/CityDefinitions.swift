/// The definitions a city runs on: the base game's, with any mods applied on top. The same
/// definitions, seed, and work make the same city.
public struct CityDefinitions: Hashable, Sendable {
    /// The three core zones, which the engine's demand, census, jobs, and traffic are written for.
    public internal(set) var zones: [TileUse: ZoneSpec]
    /// The zone types built on the core zones, by id. A zone of a type is its core zone with the
    /// type's own name, price, and numbers, sharing its core zone's demand.
    public private(set) var zoneTypes: [String: ZoneSpec] = [:]
    public internal(set) var plants: [TileUse: PlantSpec]
    public internal(set) var services: [TileUse: ServiceSpec]
    public internal(set) var facilities: [TileUse: FacilitySpec]
    /// The services mods add, which their buildings provide. The game has none of its own.
    public internal(set) var publicServices: [PublicServiceSpec] = []
    /// The buildings there are beyond the engine's own, the game's first and then the mods'.
    public internal(set) var buildings: [BuildingSpec]
    public var infrastructure: InfrastructureSpec
    public var economy: EconomySpec
    /// In the order the player is shown them.
    public var ordinances: [OrdinanceSpec]
    /// Who advises the mayor, in the order the player is shown them.
    public internal(set) var advisors: [AdvisorSpec]
    /// What they speak up about. Each is one of theirs.
    public internal(set) var advisorTopics: [AdvisorTopic]
    /// Who brings the residents' petitions.
    public internal(set) var petitioners: [PetitionerSpec]
    /// The mods applied, in order; empty for the base game.
    public var mods: [AppliedMod] = []

    // How many people a city has before an advisor has good news of it: a town of some size, as
    // Micropolis' smallest cities are.
    private static let goodNewsFrom = 5000

    public init(
        zones: [ZoneSpec], plants: [PlantSpec], services: [ServiceSpec], facilities: [FacilitySpec], buildings: [BuildingSpec] = [],
        infrastructure: InfrastructureSpec, economy: EconomySpec, ordinances: [OrdinanceSpec],
        advisors: [AdvisorSpec] = [], advisorTopics: [AdvisorTopic] = [], petitioners: [PetitionerSpec] = [], mods: [AppliedMod] = []
    ) {
        self.zones = Dictionary(uniqueKeysWithValues: zones.map { ($0.use, $0) })
        self.plants = Dictionary(uniqueKeysWithValues: plants.map { ($0.use, $0) })
        self.services = Dictionary(uniqueKeysWithValues: services.map { ($0.use, $0) })
        self.facilities = Dictionary(uniqueKeysWithValues: facilities.map { ($0.use, $0) })
        self.buildings = buildings
        self.infrastructure = infrastructure
        self.economy = economy
        self.ordinances = ordinances
        self.advisors = advisors
        self.advisorTopics = advisorTopics
        self.petitioners = petitioners
        self.mods = mods
    }

    /// Who brings petitions over an issue, or nil when nobody in particular does. A mod's comes
    /// before the game's.
    public func petitioner(for issue: CityCondition) -> PetitionerSpec? { petitioners.last { $0.issue == issue } }

    /// Who brings a petition: for a deal, whoever offers it.
    public func petitioner(for petition: Petition) -> PetitionerSpec? {
        if case .deal(_, let deal) = petition, let offering = petitioners.first(where: { $0.id == deal.petitioner }) { return offering }
        return petition.spec.flatMap { petitioner(for: $0.condition) }
    }

    // The specs for a use. Every zone, plant, service, and facility use has one in the base game,
    // and a mod can only change them, so asking for one that isn't there is a programmer error.

    public func zone(_ use: TileUse) -> ZoneSpec {
        guard let spec = zones[use] else { preconditionFailure("\(use) is not a zone") }
        return spec
    }

    /// The spec a zone grows by, from its centre: its zone type's, or its core zone's when it has
    /// none, or the type isn't one these definitions have on that core zone, as when the mod that
    /// adds it isn't installed.
    public func zone(of center: TileState, on map: TileMap) -> ZoneSpec {
        if center.type > 0, let id = map.typeID(center.type), let type = zoneTypes[id], type.use == center.use {
            return type
        }
        return zone(center.use)
    }

    /// Adds a zone type, refusing one whose id is taken or whose numbers don't fit its core zone.
    /// It keeps its core zone's levels and land-value classes, which fix the size of its drawings.
    public mutating func addZoneType(_ type: ZoneSpec) throws(FormatError) {
        guard zoneTypes[type.id] == nil else { throw FormatError("zone type '\(type.id)': the id is already taken.") }
        try setZoneType(type)
    }

    /// Adds a zone type as `addZoneType` does, or puts it in place of the one with its id, as a
    /// later mod's change wins.
    mutating func setZoneType(_ type: ZoneSpec) throws(FormatError) {
        let id = type.id
        guard !id.isEmpty, id == id.trimmingWhitespace, id.count <= SpecFormat.maxNameLength else {
            throw FormatError("zone type '\(id)': its id needs 1 to \(SpecFormat.maxNameLength) characters, with no space at either end.")
        }
        guard let core = zones[type.use] else { throw FormatError("zone type '\(id)': \(type.use) isn't a core zone to build on.") }
        guard !zones.values.contains(where: { $0.id == id }) else {
            throw FormatError("zone type '\(id)': the id is already taken.")
        }
        guard (1...SpecFormat.maxNameLength).contains(type.name.count) else {
            throw FormatError("zone type '\(id)': its name needs 1 to \(SpecFormat.maxNameLength) characters.")
        }
        guard (0...SpecFormat.maxPrice).contains(type.price) else {
            throw FormatError("zone type '\(id)': its price needs to be 0 to \(SpecFormat.maxPrice).")
        }
        guard type.levels == core.levels, type.populations.allSatisfy({ (0...SpecFormat.maxPopulation).contains($0) }) else {
            throw FormatError("zone type '\(id)': needs \(core.levels) populations, as \(core.name) has, each 0 to \(SpecFormat.maxPopulation).")
        }
        guard type.valueClasses == core.valueClasses else {
            throw FormatError("zone type '\(id)': needs \(core.valueClasses) land-value classes, as \(core.name) has.")
        }
        guard type.houses == 0 || (type.use == .residential && type.houses < ZoneLayout.parts) else {
            throw FormatError("zone type '\(id)': only a residential zone grows single houses, 0 to \(ZoneLayout.parts - 1) of them.")
        }
        guard !type.tripsTo.isEmpty, type.tripsTo.allSatisfy(\.isZone), Set(type.tripsTo).count == type.tripsTo.count else {
            throw FormatError("zone type '\(id)': its trips need one to three different core zones to go to.")
        }
        for (file, what) in [(type.drawings, "drawings"), (type.icon, "icon"), (type.selectedIcon, "selectedIcon")] {
            if let file, file.trimmingWhitespace.isEmpty { throw FormatError("zone type '\(id)': its \(what) can't be empty.") }
        }
        guard type.selectedIcon == nil || type.icon != nil else {
            throw FormatError("zone type '\(id)': a selectedIcon needs an icon to go with it.")
        }
        zoneTypes[id] = type
    }

    public func plant(_ use: TileUse) -> PlantSpec {
        guard let spec = plants[use] else { preconditionFailure("\(use) is not a power plant") }
        return spec
    }

    public func service(_ use: TileUse) -> ServiceSpec {
        guard let spec = services[use] else { preconditionFailure("\(use) is not a service building") }
        return spec
    }

    public func facility(_ use: TileUse) -> FacilitySpec {
        guard let spec = facilities[use] else { preconditionFailure("\(use) is not a stadium, seaport, or airport") }
        return spec
    }

    public func publicService(_ id: String) -> PublicServiceSpec? { publicServices.first { $0.id == id } }

    public func building(_ id: String) -> BuildingSpec? { buildings.first { $0.id == id } }

    /// The building a centre is, or nil when it's one of the engine's own, or one these definitions
    /// don't have, as when the mod that adds it isn't installed.
    public func building(of center: TileState, on map: TileMap) -> BuildingSpec? {
        guard center.use.holdsBuildings, center.type > 0, let building = map.typeID(center.type).flatMap(building), building.standsOn == center.use else { return nil }
        return building
    }

    /// How many tiles the power plant or building centred here can power, or nil for one that makes no power.
    public func power(of center: TileState, on map: TileMap) -> Int? {
        if center.use.isPowerPlant { return plant(center.use).capacity }
        return building(of: center, on: map).flatMap { $0.power > 0 ? $0.power : nil }
    }

    public func lender(_ id: String) -> LenderSpec? {
        economy.lenders.first { $0.id == id }
    }

    public func ordinance(_ id: String) -> OrdinanceSpec? {
        ordinances.first { $0.id == id }
    }

    /// What a tool costs before clearing the ground, as its button shows it.
    public func cost(of action: BuildAction) -> Int {
        switch action {
        case .road: infrastructure.road
        case .bulldoze: infrastructure.bulldozer
        case .powerLine: infrastructure.powerLine
        case .park: infrastructure.park
        case .rail: infrastructure.rail
        default:
            switch action.use {
            case let use where use.isZone: zone(use).price
            case let use where use.isPowerPlant: plant(use).price
            case let use where use.isService: service(use).price
            case let use where use.isFacility: facility(use).price
            default: 0
            }
        }
    }
}

extension CityDefinitions {
    /// The id of the game's own small building, which one with no drawing of its own looks like.
    public static let solarPanel = "solar-panel"

    /// The base game, with Micropolis' numbers; ordinances and influences are CityLimits' own, as
    /// Tony Bark chose them.
    public static let base = CityDefinitions(
        zones: [
            ZoneSpec(
                id: "residential", use: .residential, name: "Residential zone", price: 100,
                populations: [16, 24, 32, 40], valueClasses: 4, houses: 8, tripsTo: [.commercial, .industrial]),
            ZoneSpec(
                id: "commercial", use: .commercial, name: "Commercial zone", price: 100,
                populations: [1, 2, 3, 4, 5], valueClasses: 4, houses: 0, tripsTo: [.residential, .commercial, .industrial]),
            ZoneSpec(
                id: "industrial", use: .industrial, name: "Industrial zone", price: 100,
                populations: [1, 2, 3, 4], valueClasses: 2, houses: 0, tripsTo: [.residential]),
        ],
        plants: [
            PlantSpec(id: "coal", use: .coalPowerPlant, name: "Coal power plant", price: 3000, upkeep: 60, capacity: 700),
            PlantSpec(id: "nuclear", use: .nuclearPowerPlant, name: "Nuclear power plant", price: 5000, upkeep: 100, capacity: 2000),
        ],
        services: [
            ServiceSpec(id: "fire", use: .fireStation, name: "Fire station", price: 500, upkeep: 100),
            ServiceSpec(id: "police", use: .policeStation, name: "Police station", price: 500, upkeep: 100),
        ],
        facilities: [
            // Seaports and airports pollute as a coal plant does, as in Micropolis. A stadium lifts
            // the land around it, and a seaport's and an airport's noise lowers it.
            FacilitySpec(
                id: "stadium", use: .stadium, name: "Stadium", price: 5000, upkeep: 50, demandCap: 500, pollution: 0,
                influences: [InfluenceSpec(effect: .landValue, strength: 20, reach: 2)]),
            FacilitySpec(
                id: "seaport", use: .seaport, name: "Seaport", price: 3000, upkeep: 50, demandCap: 70, pollution: 100,
                influences: [InfluenceSpec(effect: .landValue, strength: -20, reach: 2)]),
            FacilitySpec(
                id: "airport", use: .airport, name: "Airport", price: 10000, upkeep: 150, demandCap: 100, pollution: 100,
                influences: [InfluenceSpec(effect: .landValue, strength: -30, reach: 3)]),
        ],
        buildings: [
            // Not for sale: it comes with a deal, offered ahead of the petitions of a city short of
            // money, or a mayor would answer those for a year before hearing of it.
            BuildingSpec(
                id: "tpaw-warehouse", name: "TPaw warehouse", money: 250,
                influences: [InfluenceSpec(effect: .crime, strength: 40, reach: 2), InfluenceSpec(effect: .pollution, strength: 40, reach: 2)],
                deal: DealSpec(petitioner: "draxon", fee: 500, rating: -6, petition: PetitionSpec(condition: .budgetTrouble, priority: 51))),
            // Fourteen match a coal plant's power for a little less money and no smoke, on over three times the land.
            BuildingSpec(id: solarPanel, name: "Solar panel", standsOn: .smallBuilding, price: 200, money: -4, power: 50),
        ],
        infrastructure: InfrastructureSpec(
            road: 10, bridge: 50, rail: 20, tunnel: 100, powerLine: 5, underwaterPowerLine: 25, park: 10, parkUpkeep: 5,
            bulldozer: 1, clearing: 1,
            // Power reaches the buildings along a road without a line beside every street;
            // Micropolis needs lines.
            roadCarriesPower: true, railCarriesPower: false),
        economy: EconomySpec(
            startingFunds: 25000, taxRate: 7,
            // Behind the petitions of a city short of money, which are at 47 to 50.
            taxCut: PetitionSpec(condition: .taxRate, limit: .above(8), priority: 45),
            // The same terms from each, as Tony Bark chose; only the amount differs.
            lenders: [
                LenderSpec(id: "acorn", name: "Acorn Savings", amount: 1000, interest: 20, years: 10),
                LenderSpec(id: "burrow", name: "Burrow & Sons", amount: 2500, interest: 20, years: 10),
                LenderSpec(id: "hoard", name: "Hoard Capital", amount: 5000, interest: 20, years: 10),
            ]),
        // Four that earn money at some cost, and six that cost money for some good. Money is per
        // 1,000 people a year, against a city of 10,000 collecting about $500 in taxes at 7%;
        // demand is in the units the tax rate pushes it by, a percent of tax being 20 to 30.
        // Residents ask for power first, then safety and clean air, then money, the least painful
        // way to raise it first, and then business.
        ordinances: [
            OrdinanceSpec(
                id: "salesTax", name: "Sales tax", money: 6, effects: [.commercialDemand: -40], category: .money,
                petition: PetitionSpec(condition: .budgetTrouble, priority: 50)),
            OrdinanceSpec(
                id: "incomeTax", name: "Income tax", money: 8, effects: [.residentialDemand: -60], category: .money,
                petition: PetitionSpec(condition: .budgetTrouble, priority: 49)),
            OrdinanceSpec(
                id: "legalizedGambling", name: "Legalized gambling", money: 10, effects: [.crime: 15], category: .money,
                petition: PetitionSpec(condition: .budgetTrouble, priority: 47)),
            OrdinanceSpec(
                id: "parkingFines", name: "Parking fines", money: 2, effects: [.traffic: -10], category: .money,
                petition: PetitionSpec(condition: .budgetTrouble, priority: 48)),
            OrdinanceSpec(
                id: "neighbourhoodWatch", name: "Neighbourhood watch", money: -5, effects: [.crime: -15], category: .safety,
                petition: PetitionSpec(condition: .crime, limit: .above(100), priority: 80),
                levels: OrdinanceLevels(base: "Volunteers", others: [
                    OrdinanceLevel(id: "patrols", name: "Night patrols", money: -9, effects: [.crime: -25]),
                    OrdinanceLevel(id: "roundTheClock", name: "Round the clock", money: -14, effects: [.crime: -35]),
                ])),
            OrdinanceSpec(
                id: "smokeDetectors", name: "Smoke detectors", money: -3, effects: [.fires: -50], category: .safety,
                petition: PetitionSpec(condition: .fires, limit: .above(0), priority: 60)),
            OrdinanceSpec(
                id: "pollutionControls", name: "Pollution controls", money: -6, effects: [.industrialPollution: -30, .industrialDemand: -40], category: .environment,
                petition: PetitionSpec(condition: .pollution, limit: .above(60), priority: 70),
                levels: OrdinanceLevels(base: "Filters", others: [
                    OrdinanceLevel(id: "inspections", name: "Inspections", money: -10, effects: [.industrialPollution: -45, .industrialDemand: -80]),
                    OrdinanceLevel(id: "strictLimits", name: "Strict limits", money: -15, effects: [.industrialPollution: -60, .industrialDemand: -140]),
                ])),
            OrdinanceSpec(
                id: "energyConservation", name: "Energy conservation", money: -4, effects: [.powerCapacity: 15], category: .environment,
                petition: PetitionSpec(condition: .brownout, priority: 90)),
            OrdinanceSpec(
                id: "tourismPromotion", name: "Tourism promotion", money: -5, effects: [.commercialDemand: 50], category: .business,
                petition: PetitionSpec(condition: .commercialDemand, limit: .below(-500), priority: 40)),
            OrdinanceSpec(
                id: "industrialPromotion", name: "Industrial promotion", money: -5, effects: [.industrialDemand: 50], category: .business,
                petition: PetitionSpec(condition: .industrialDemand, limit: .below(-500), priority: 30)),
        ],
        // Three share every topic, as Tony Bark chose; a mod's advisor can take some over. Most
        // hold where the city's own messages and headlines start to complain of the same thing.
        advisors: [
            AdvisorSpec(id: "finance", name: "Kit Welsh"), AdvisorSpec(id: "planning", name: "Ciara Diamond"), AdvisorSpec(id: "transport", name: "Zack Casey"),
        ],
        advisorTopics: [
            AdvisorTopic(id: "loan", advisor: "finance", condition: .loanTrouble),
            AdvisorTopic(id: "budget", advisor: "finance", condition: .budgetTrouble),
            AdvisorTopic(id: "taxes", advisor: "finance", condition: .taxRate, limit: .above(12)),
            AdvisorTopic(id: "fireFunding", advisor: "finance", condition: .fireFunding, limit: .below(70)),
            AdvisorTopic(id: "policeFunding", advisor: "finance", condition: .policeFunding, limit: .below(70)),
            AdvisorTopic(id: "crime", advisor: "finance", condition: .crime, limit: .above(100)),
            AdvisorTopic(id: "power", advisor: "planning", condition: .brownout),
            AdvisorTopic(id: "pollution", advisor: "planning", condition: .pollution, limit: .above(60)),
            AdvisorTopic(id: "unpopular", advisor: "planning", condition: .mayorRating, limit: .below(-25)),
            AdvisorTopic(id: "housing", advisor: "planning", condition: .residentialDemand, limit: .above(CityDemand.residentialLimit / 2)),
            AdvisorTopic(id: "shops", advisor: "planning", condition: .commercialDemand, limit: .above(CityDemand.businessLimit / 2)),
            AdvisorTopic(id: "jobs", advisor: "planning", condition: .industrialDemand, limit: .above(CityDemand.businessLimit / 2)),
            AdvisorTopic(id: "traffic", advisor: "transport", condition: .traffic, limit: .above(60)),
            AdvisorTopic(id: "roads", advisor: "transport", condition: .roadFunding, limit: .below(63)),
            // Good news, which of Micropolis' cities only the better run would earn.
            AdvisorTopic(id: "safeStreets", advisor: "finance", condition: .crime, limit: .below(45), people: goodNewsFrom),
            AdvisorTopic(id: "cleanAir", advisor: "planning", condition: .pollution, limit: .below(50), people: goodNewsFrom),
            AdvisorTopic(id: "popular", advisor: "planning", condition: .mayorRating, limit: .above(50), people: goodNewsFrom),
            AdvisorTopic(id: "clearRoads", advisor: "transport", condition: .traffic, limit: .below(20), people: goodNewsFrom),
        ],
        petitioners: [
            PetitionerSpec(id: "otis", name: "Otis Mole", issue: .brownout), PetitionerSpec(id: "margo", name: "Margo Heron", issue: .crime),
            PetitionerSpec(id: "priya", name: "Dr. Priya Salamander", issue: .pollution), PetitionerSpec(id: "fern", name: "Fern Hedgehog", issue: .fires),
            PetitionerSpec(id: "clement", name: "Clement Magpie", issue: .budgetTrouble), PetitionerSpec(id: "rosa", name: "Rosa Otter", issue: .commercialDemand),
            PetitionerSpec(id: "hank", name: "Hank Moose", issue: .industrialDemand), PetitionerSpec(id: "doris", name: "Doris Goose", issue: .taxRate),
            PetitionerSpec(id: "draxon", name: "Draxon Tigerpaw", issue: nil),
        ])
}
