import CityLimitsCore
import CityLimitsText

/// A tool the player can hold: one that builds, or Query, which reads what a tile is. They're
/// in the order their groups show them.
enum Tool: CaseIterable, Hashable {
    case query, bulldozer, road, rail, powerLine, residential, commercial, industrial
    case coalPowerPlant, nuclearPowerPlant, fireStation, policeStation, park, stadium, seaport, airport
    /// Places one of the definitions' buildings: one for sale, on the building shelf, or one the city was
    /// offered, which the Meet window hands over.
    case building

    /// The group it's in, or nil for one with a button of its own.
    var group: ToolGroup? {
        switch self {
        case .query, .bulldozer, .building: nil
        case .road, .rail, .powerLine: .lines
        case .residential, .commercial, .industrial: .zones
        case .coalPowerPlant, .nuclearPowerPlant, .fireStation, .policeStation, .park, .stadium, .seaport, .airport: .buildings
        }
    }

    /// What the tool does to the map, or nil for Query.
    var action: BuildAction? {
        switch self {
        case .query: nil
        case .road: .road
        case .residential: .zoneResidential
        case .commercial: .zoneCommercial
        case .industrial: .zoneIndustrial
        case .bulldozer: .bulldoze
        case .coalPowerPlant: .coalPowerPlant
        case .nuclearPowerPlant: .nuclearPowerPlant
        case .powerLine: .powerLine
        case .fireStation: .fireStation
        case .policeStation: .policeStation
        case .park: .park
        case .rail: .rail
        case .stadium: .stadium
        case .seaport: .seaport
        case .airport: .airport
        case .building: .building
        }
    }

    var name: String {
        switch self {
        case .query: gameText.string(ToolText.query)
        case .road: gameText.string(ToolText.road)
        case .residential: gameText.string(ToolText.residential)
        case .commercial: gameText.string(ToolText.commercial)
        case .industrial: gameText.string(ToolText.industrial)
        case .bulldozer: gameText.string(ToolText.bulldozer)
        case .coalPowerPlant: gameText.string(ToolText.coalPowerPlant)
        case .nuclearPowerPlant: gameText.string(ToolText.nuclearPowerPlant)
        case .powerLine: gameText.string(ToolText.powerLine)
        case .fireStation: gameText.string(ToolText.fireStation)
        case .policeStation: gameText.string(ToolText.policeStation)
        case .park: gameText.string(ToolText.park)
        case .rail: gameText.string(ToolText.rail)
        case .stadium: gameText.string(ToolText.stadium)
        case .seaport: gameText.string(ToolText.seaport)
        case .airport: gameText.string(ToolText.airport)
        // What's held is the building, which has a name of its own.
        case .building: ""
        }
    }

    /// A few letters, for a button whose icon is missing.
    var shortName: String {
        switch self {
        case .query: gameText.string(ToolText.queryShort)
        case .road: gameText.string(ToolText.roadShort)
        case .residential: gameText.string(ToolText.residentialShort)
        case .commercial: gameText.string(ToolText.commercialShort)
        case .industrial: gameText.string(ToolText.industrialShort)
        case .bulldozer: gameText.string(ToolText.bulldozerShort)
        case .coalPowerPlant: gameText.string(ToolText.coalPowerPlantShort)
        case .nuclearPowerPlant: gameText.string(ToolText.nuclearPowerPlantShort)
        case .powerLine: gameText.string(ToolText.powerLineShort)
        case .fireStation: gameText.string(ToolText.fireStationShort)
        case .policeStation: gameText.string(ToolText.policeStationShort)
        case .park: gameText.string(ToolText.parkShort)
        case .rail: gameText.string(ToolText.railShort)
        case .stadium: gameText.string(ToolText.stadiumShort)
        case .seaport: gameText.string(ToolText.seaportShort)
        case .airport: gameText.string(ToolText.airportShort)
        case .building: ""
        }
    }

    /// Its icon's file in `Assets/tools`, without `.png`, or nil for one with no button; the highlighted one adds `hi`.
    var iconName: String? {
        switch self {
        case .query: "icqry"
        case .road: "icroad"
        case .residential: "icres"
        case .commercial: "iccom"
        case .industrial: "icind"
        case .bulldozer: "icbulldozer"
        case .coalPowerPlant: "iccoal"
        case .nuclearPowerPlant: "icnuc"
        case .powerLine: "icwire"
        case .fireStation: "icfire"
        case .policeStation: "icpol"
        case .park: "icpark"
        case .rail: "icrail"
        case .stadium: "icstad"
        case .seaport: "icseap"
        case .airport: "icairp"
        case .building: nil
        }
    }

    /// What it costs, as its button says, before clearing the ground.
    func price(_ definitions: CityDefinitions) -> String {
        action.map { Figures.money(definitions.cost(of: $0)) } ?? gameText.string(ToolText.free)
    }
}

/// What the player holds: one of the game's tools, or a zone tool laying one of the
/// definitions' zone types, which draws with its core zone's icon until it has its own, or one of
/// the definitions' buildings.
struct PaletteTool: Hashable {
    let tool: Tool
    /// The zone type a zone tool lays, or nil for the tool itself.
    let zoneType: ZoneSpec?
    /// The building the building tool places.
    let building: BuildingSpec?
    /// Whether that's one the city was offered, which is free and placed once.
    let isOffered: Bool

    init(_ tool: Tool) {
        self.tool = tool
        (zoneType, building, isOffered) = (nil, nil, false)
    }

    init(offered building: BuildingSpec) {
        tool = .building
        (zoneType, self.building, isOffered) = (nil, building, true)
    }

    /// The tool of a building for sale.
    init(building: BuildingSpec) {
        tool = .building
        (zoneType, self.building, isOffered) = (nil, building, false)
    }

    /// A zone type's tool, on its core zone's; nil for a type on no core zone there's a tool for.
    init?(zoneType: ZoneSpec) {
        guard let core = Tool.allCases.first(where: { $0.action?.use == zoneType.use && $0.action?.laysZones == true }) else { return nil }
        tool = core
        (self.zoneType, building, isOffered) = (zoneType, nil, false)
    }

    var action: BuildAction? { building.map(BuildAction.init(placing:)) ?? tool.action }

    /// The group that opens on it, or nil for one with a button of its own, or none.
    var group: ToolGroup? { building != nil && !isOffered ? .buildings : tool.group }

    /// The tab of the building shelf it's under, or nil for what isn't on the shelf.
    func shelfTab(_ definitions: CityDefinitions) -> ShelfTab? {
        guard group == .buildings else { return nil }
        guard let building else {
            return switch tool {
            case .coalPowerPlant, .nuclearPowerPlant: .power
            case .fireStation, .policeStation: .safety
            case .seaport, .airport: .ports
            default: .leisure
            }
        }
        if building.isPowerSource { return .power }
        if let service = building.provides?.service { return .service(service) }
        return isReward(definitions) ? .landmarks : .other
    }

    /// The building held for a place, when it's one the city was offered.
    var offered: BuildingSpec? { isOffered ? building : nil }

    /// What a stroke of it names: the zone type, or the building.
    var type: String? { zoneType?.id ?? building?.id }

    /// In title case, as any button's, whoever wrote it.
    var name: String { GameText.headlineCase(zoneType?.name ?? building?.name ?? tool.name) }

    /// The name a building of it is unlocked by, or nil for what can't be locked. One the city was offered is
    /// unlocked already.
    var unlockName: String? {
        guard !isOffered, let action else { return nil }
        return action.namesBuilding ? building?.id : UnlockSpec.name(of: action.use)
    }

    /// The tool of something that has to be unlocked, by its name, or nil for what there's no such building of.
    static func unlocked(by name: String, _ definitions: CityDefinitions) -> PaletteTool? {
        Tool.allCases.first { PaletteTool($0).unlockName == name }.map(PaletteTool.init) ?? definitions.building(name).map(PaletteTool.init(building:))
    }

    /// Whether the player can pick it up: a building with no price only comes with a deal, or as a reward.
    func isForSale(_ definitions: CityDefinitions) -> Bool { building.map(definitions.isForSale) ?? true }

    /// Whether it's free and one to a city, for having earned it.
    func isReward(_ definitions: CityDefinitions) -> Bool { unlockName.map(definitions.isReward) == true }

    /// What it costs to build, and to run in a year, in a line.
    func costs(_ definitions: CityDefinitions) -> String {
        guard isForSale(definitions) else { return gameText.string(MilestoneText.inADeal) }
        let yearly = yearlyCost(definitions)
        if isReward(definitions) {
            if yearly == 0 { return gameText.string(MilestoneText.freeToBuild) }
            return gameText.string(yearly > 0 ? MilestoneText.freeToBuildAndRun : .freeToBuildAndEarns, Figures.money(abs(yearly)))
        }
        let price = Figures.money(building?.price ?? action.map(definitions.cost) ?? 0)
        if yearly == 0 { return gameText.string(MilestoneText.toBuild, price) }
        return gameText.string(yearly > 0 ? MilestoneText.toBuildAndRun : .toBuildAndEarns, price, Figures.money(abs(yearly)))
    }

    /// What it costs to run in a year, below zero for one that makes money.
    func yearlyCost(_ definitions: CityDefinitions) -> Int {
        if let building { return -building.money }
        guard let use = action?.use else { return 0 }
        return definitions.plants[use]?.upkeep ?? definitions.services[use]?.upkeep ?? definitions.facilities[use]?.upkeep ?? 0
    }

    /// A few letters, for a button whose icon is missing.
    var shortName: String { (zoneType?.name ?? building?.name).map { String($0.prefix(3)) } ?? tool.shortName }

    /// The letter a zone type's button carries over its core zone's icon, or a building's over what it
    /// stands on.
    var badge: String? { (zoneType?.name ?? building?.name)?.first.map { String($0).uppercased() } }

    /// Its name and price, and what it costs or earns a year when it's one the definitions have.
    func heading(_ definitions: CityDefinitions) -> String {
        if let building, !isOffered, building.money != 0 {
            let key: ToolText = building.money < 0 ? .namePriceAndCost : .namePriceAndIncome
            return gameText.string(key, name, price(definitions), Figures.money(abs(building.money)))
        }
        return gameText.string(ToolText.nameAndPrice, name, price(definitions))
    }

    /// Its name in the screen's snapshot: its tool's case, or a zone type's or a building's id.
    var snapshotName: String { type ?? "\(tool)" }

    func price(_ definitions: CityDefinitions) -> String {
        if isReward(definitions) { return gameText.string(ToolText.free) }
        if let building {
            return building.price.flatMap { isOffered ? nil : Figures.money($0) } ?? gameText.string(ToolText.free)
        }
        return zoneType.map { Figures.money($0.price) } ?? tool.price(definitions)
    }
}

/// A button on the strip that opens several tools: a row of them, or the building shelf. Its raw value is its
/// region's name in `Interface/tools.uix` and its icon's in `Assets/groups`.
enum ToolGroup: String, CaseIterable {
    case lines, zones, buildings

    var name: String {
        switch self {
        case .lines: gameText.string(ToolText.linesGroup)
        case .zones: gameText.string(ToolText.zonesGroup)
        case .buildings: gameText.string(ToolText.buildingsGroup)
        }
    }

    /// Its tools, the game's own first. After the zones come the definitions' zone types: residential's, then
    /// commercial's, then industrial's, each by name. After the buildings come those the definitions put up for sale.
    func tools(_ definitions: CityDefinitions) -> [PaletteTool] {
        let own = Tool.allCases.filter { $0.group == self }.map(PaletteTool.init)
        switch self {
        case .lines: return own
        case .buildings: return own + definitions.buildings.filter(definitions.isForSale).map(PaletteTool.init(building:))
        case .zones:
            let order: [TileUse] = [.residential, .commercial, .industrial]
            let types = definitions.zoneTypes.values
                .sorted { (order.firstIndex(of: $0.use) ?? 0, $0.name, $0.id) < (order.firstIndex(of: $1.use) ?? 0, $1.name, $1.id) }
            return own + types.compactMap(PaletteTool.init(zoneType:))
        }
    }
}

/// What the player reads beside the pointer about a stroke: what it would cost while it's being
/// dragged, and what it came to once it's let go.
enum StrokeText {
    static func preview(_ plan: BuildPlan) -> String {
        if let result = plan.emptyResult { return empty(result) }
        return plan.isFree ? gameText.string(ToolText.previewFree) : gameText.string(ToolText.price, plan.cost)
    }

    /// What a building would reach, a line for its service and one for each thing it would change.
    static func reach(_ reach: ReachPreview, _ definitions: CityDefinitions) -> [String] {
        let service = reach.cover.map { cover in
            let name = name(of: cover.service, definitions)
            return cover.percent == cover.percentNow
                ? gameText.string(ToolText.serviceStillReaches, name, cover.percent)
                : gameText.string(ToolText.serviceWouldReach, name, cover.percentNow, cover.percent)
        }
        return [service].compactMap(\.self) + reach.changes.map { gameText.string(key(for: $0), $0.percent) }
    }

    private static func name(of service: CoveringService, _ definitions: CityDefinitions) -> String {
        switch service {
        case .fire: gameText.string(DataText.fireMap)
        case .police: gameText.string(DataText.policeMap)
        case .publicService(let id): definitions.publicService(id)?.name ?? id
        }
    }

    private static func key(for change: ReachPreview.Change) -> ToolText {
        switch change.effect {
        case .pollution: change.rises ? .morePollution : .lessPollution
        case .crime: change.rises ? .moreCrime : .lessCrime
        case .landValue: change.rises ? .higherLandValue : .lowerLandValue
        }
    }

    static func result(_ action: BuildAction, _ result: BuildResult, free: Bool) -> String {
        guard result.changed else { return empty(result) }
        let price = free ? gameText.string(ToolText.forFree) : gameText.string(ToolText.forPrice, result.cost)
        let zoned = result.tilesChanged / ZoneLayout.parts
        let tiles = tiles(result.tilesChanged)
        switch action {
        case .bulldoze: return gameText.string(ToolText.cleared, tiles, price)
        case .road: return gameText.string(ToolText.builtRoad, tiles, price)
        case .rail: return gameText.string(ToolText.laidRail, tiles, price)
        case .park: return gameText.string(ToolText.laidPark, tiles, price)
        case .powerLine: return gameText.string(ToolText.strungPowerLine, tiles, price)
        case .coalPowerPlant: return gameText.string(ToolText.builtCoalPlant, price)
        case .nuclearPowerPlant: return gameText.string(ToolText.builtNuclearPlant, price)
        case .fireStation: return gameText.string(ToolText.builtFireStation, price)
        case .policeStation: return gameText.string(ToolText.builtPoliceStation, price)
        case .stadium: return gameText.string(ToolText.builtStadium, price)
        case .seaport: return gameText.string(ToolText.builtSeaport, price)
        case .airport: return gameText.string(ToolText.builtAirport, price)
        case .building: return gameText.string(ToolText.builtBuilding, price)
        case .smallBuilding:
            let built = result.tilesChanged / Footprint.parts(action.use.footprint)
            return built == 1 ? gameText.string(ToolText.builtBuilding, price) : gameText.string(ToolText.builtBuildings, built, price)
        case .zoneResidential, .zoneCommercial, .zoneIndustrial:
            let zones = zoned == 1 ? gameText.string(ToolText.oneZone) : gameText.string(ToolText.zones, zoned)
            return gameText.string(ToolText.zoned, zones, price)
        }
    }

    /// What came of undoing or redoing a stroke.
    static func result(of command: CityCommand, _ result: CommandResult) -> String {
        switch result {
        case .built(let result):
            let tiles = tiles(result.tilesChanged)
            if command == .redo {
                return gameText.string(ToolText.redone, tiles, result.cost == 0 ? gameText.string(ToolText.forFree) : gameText.string(ToolText.forPrice, result.cost))
            }
            return result.cost == 0 ? gameText.string(ToolText.undone, tiles) : gameText.string(ToolText.undoneForMoney, tiles, result.cost)
        case .refused(.nothingToUndo): return gameText.string(ToolText.nothingToUndo)
        case .refused(.nothingToRedo): return gameText.string(ToolText.nothingToRedo)
        case .refused(let reason): return reason.words
        case .done: return ""
        }
    }

    private static func tiles(_ count: Int) -> String {
        count == 1 ? gameText.string(ToolText.oneTile) : gameText.string(ToolText.tiles, count)
    }

    // Why a stroke changes nothing, in the same words before it's let go as after.
    private static func empty(_ result: BuildResult) -> String {
        switch (result.status, result.reason) {
        case (.unchanged, .alreadyDone): return gameText.string(ToolText.alreadyDone)
        case (.unchanged, _): return gameText.string(ToolText.nothingToClear)
        case (.refused, .partOfAZone): return gameText.string(ToolText.partOfAZone)
        case (.refused, .onFire): return gameText.string(ToolText.onFire)
        case (.refused, .flooded): return gameText.string(ToolText.flooded)
        case (.refused, .radioactive): return gameText.string(ToolText.radioactive)
        case (.refused, .notEnoughFunds): return gameText.string(ToolText.notEnoughMoney, result.cost)
        case (.refused, .cannotBuildHere): return gameText.string(ToolText.cannotBuildHere)
        case (.refused, .offTheMap): return gameText.string(ToolText.offTheMap)
        case (.refused, .unknownZoneType): return gameText.string(ToolText.zoneTypeMissing)
        case (.refused, .tooManyZoneTypes): return gameText.string(ToolText.tooManyZoneTypes)
        case (.refused, .unknownBuilding): return gameText.string(ToolText.buildingMissing)
        case (.refused, .notForSale): return gameText.string(ToolText.notForSale)
        case (.refused, .locked): return gameText.string(ToolText.locked)
        case (.refused, .oneToACity): return gameText.string(ToolText.oneToACity)
        default: return gameText.string(ToolText.refused)
        }
    }
}
