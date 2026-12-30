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
    /// The towns a new city's neighbours are picked from.
    public internal(set) var neighbours: [NeighbourSpec]
    /// What a city has to be to have some things, by the name `CityUnlocks` has for each. The
    /// base game has none yet.
    public internal(set) var unlocks: [String: UnlockSpec] = [:]
    /// The mods applied, in order; empty for the base game.
    public var mods: [AppliedMod] = []

    public init(
        zones: [ZoneSpec], plants: [PlantSpec], services: [ServiceSpec], facilities: [FacilitySpec], buildings: [BuildingSpec] = [],
        infrastructure: InfrastructureSpec, economy: EconomySpec, ordinances: [OrdinanceSpec],
        advisors: [AdvisorSpec] = [], advisorTopics: [AdvisorTopic] = [], petitioners: [PetitionerSpec] = [],
        neighbours: [NeighbourSpec] = NeighbourSpec.first, mods: [AppliedMod] = []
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
        self.neighbours = neighbours
        self.mods = mods
    }

    /// Who brings petitions over an issue, or nil when nobody in particular does. A mod's comes
    /// before the game's.
    public func petitioner(for issue: CityCondition) -> PetitionerSpec? { petitioners.last { $0.issue == issue } }

    public func neighbour(_ id: String) -> NeighbourSpec? { neighbours.first { $0.id == id } }

    /// Whether there's a petitioner or an advisor by this id, for a mod's script to speak as.
    public func hasSomeone(_ id: String) -> Bool { petitioners.contains { $0.id == id } || advisors.contains { $0.id == id } }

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
    /// Tony Bark chose them. They're in its files, in `citylimits-content`, laid out as a mod's are.
    public static var base: CityDefinitions { BaseGame.bundled.definitions }

    /// These without the base game's own locks, for a challenge, which may start with a town too small for what it asks
    /// for. A lock a challenge or a mod adds, or changes, stays.
    var withoutGameLocks: CityDefinitions {
        var definitions = self
        let games = Self.base.unlocks
        definitions.unlocks = unlocks.filter { games[$0.key] != $0.value }
        return definitions
    }
}
