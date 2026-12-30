import CityLimitsCore
import CityLimitsNetwork

/// What an agent is told, as JSON. Whatever players wrote themselves, down to a city's name, is
/// under `fromPlayers` and nowhere else, so it can always be told from what the game says.
enum Report {
    static func fromPlayers(_ texts: [(String, String?)], mods: [String] = [], ordinances: [String] = []) -> (key: String, value: JSON) {
        let fields = texts.compactMap { key, text in text.map { (key: key, value: JSON.string($0)) } }
        let lists = [("mods", mods), ("ordinances", ordinances)].filter { !$0.1.isEmpty }.map { (key: $0.0, value: JSON.array($0.1.map(JSON.string))) }
        return ("fromPlayers", .object(fields + lists))
    }

    private static func numbers(_ fields: [(String, Int)]) -> JSON { .object(fields.map { ($0.0, .int($0.1)) }) }

    static func city(_ quarter: RegionLand.Quarter, _ city: CitySimulation) -> JSON {
        let (budget, year, buildings) = (city.budget, city.estimateBudget(), Buildings(in: city))
        // A mod's author named its ordinances.
        let isOwn = { (id: String) in CityDefinitions.base.ordinance(id) != nil }
        return .object([
            ("city", .string(quarter.rawValue)), ("date", .string("\(city.date)")), ("people", .int(city.census.cityPopulation)), ("funds", .int(city.treasury.funds)),
            ("budget", numbers([
                ("taxPercent", budget.taxRate), ("roadsPercent", budget.roadFunding), ("firePercent", budget.fireFunding), ("policePercent", budget.policeFunding),
                ("yearlyIncome", year.income), ("yearlyExpenses", year.expenses),
            ])),
            ("demand", numbers([("residential", city.demand.residential), ("commercial", city.demand.commercial), ("industrial", city.demand.industrial)])),
            ("zones", numbers([("residential", buildings.count(.residential)), ("commercial", buildings.count(.commercial)), ("industrial", buildings.count(.industrial))])),
            ("power", numbers([
                ("plants", buildings.powerPlants), ("capacityTiles", city.power.capacity), ("usedTiles", city.power.poweredTileCount),
                ("zonesAndBuildingsWithout", buildings.withoutPower),
            ])),
            ("averages", numbers([
                ("landValue", city.maps.landValueAverage), ("pollution", city.maps.pollutionAverage), ("crime", city.maps.crimeAverage), ("traffic", city.traffic.average),
            ])),
            ("ordinances", .array(city.ordinances.enacted.filter(isOwn).map(JSON.string))),
            ("problems", .array(problems(of: city, buildings).map(JSON.string))),
            ("disasters", .array(city.disastersUnderWay.map { .string($0.rawValue) })),
            ("neighbours", .array(Side.allCases.compactMap { side in
                city.neighbours.nextDoor[side].map { next in
                    .object([
                        ("side", .string(side.name.lowercased())), ("people", .int(next.people)), ("joinedByRoad", .bool(next.joined.contains(.road))),
                        ("joinedByRail", .bool(next.joined.contains(.rail))), ("joinedByPower", .bool(next.joined.contains(.power))), fromPlayers([("name", next.name)]),
                    ])
                }
            })),
            fromPlayers([("name", city.name)], ordinances: city.ordinances.enacted.filter { !isOwn($0) }),
        ])
    }

    // The states a mayor would do something about, by the names the headlines have for them: the game's news, then what its code finds.
    static let newsOfTrouble = ["highTaxes", "housingShortage", "shopsWanted", "jobsWanted", "emptyHomes", "inTheRed", "fundsLow", "heavyTraffic"]
    private static let troubles: [HeadlineOccasion] = [.firesOutOfReach, .fireFundingCut, .homesByWoods]
    private static let caps: [(cap: DemandCaps, message: CityMessage)] = [(.residential, .needStadium), (.commercial, .needAirport), (.industrial, .needSeaport)]

    private static func problems(of city: CitySimulation, _ buildings: Buildings) -> [String] {
        newsOfTrouble.filter { id in NewsTrigger.games.contains { $0.id == id && $0.holds(in: city) } }
            + troubles.filter { $0.holds(in: city) }.map(\.rawValue) + (buildings.withoutPower > 0 ? ["unpowered"] : []) + (city.power.isBrownedOut ? [CityMessage.brownouts.rawValue] : [])
            + caps.filter { city.facilities.caps.contains($0.cap) }.map(\.message.rawValue)
    }

    /// What stands on the map. The simulation's own counts start over every few steps, and are
    /// short until they're done.
    private struct Buildings {
        private var counts: [TileUse: Int] = [:]
        private(set) var withoutPower = 0
        private(set) var powerPlants = 0

        init(in city: CitySimulation) {
            let map = city.map
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y].isBuildingCenter {
                    counts[map[x, y].use, default: 0] += 1
                    if city.definitions.power(of: map[x, y], on: map) != nil {
                        powerPlants += 1
                    } else if !map[x, y].powered {
                        withoutPower += 1
                    }
                }
            }
        }

        func count(_ use: TileUse) -> Int { counts[use] ?? 0 }
    }

    // MARK: The map

    static func map(_ quarter: RegionLand.Quarter, _ city: CitySimulation, _ area: MapArea) -> JSON {
        var used = Set<Mark>()
        let rows = (area.y..<area.y + area.height).map { y in
            String((area.x..<area.x + area.width).map { x in
                let mark = Mark(of: city, x, y)
                used.insert(mark)
                return mark.rawValue
            })
        }
        return .object([
            ("city", .string(quarter.rawValue)), ("date", .string("\(city.date)")), ("x", .int(area.x)), ("y", .int(area.y)),
            ("legend", .object(Mark.allCases.filter(used.contains).map { (String($0.rawValue), .string($0.meaning)) })), ("rows", .array(rows.map(JSON.string))),
        ])
    }
}

/// A part of a city's map, checked to be on it.
struct MapArea: Equatable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int

    /// Whatever isn't given reaches as far as the map does.
    init(x: Int? = nil, y: Int? = nil, width: Int? = nil, height: Int? = nil) throws(FormatError) {
        let (mapWidth, mapHeight) = (TileMap.defaultWidth, TileMap.defaultHeight)
        (self.x, self.y) = (x ?? 0, y ?? 0)
        try JSONFields.check(self.x, in: 0...mapWidth - 1, at: "x")
        try JSONFields.check(self.y, in: 0...mapHeight - 1, at: "y")
        (self.width, self.height) = (width ?? mapWidth - self.x, height ?? mapHeight - self.y)
        try JSONFields.check(self.width, in: 1...mapWidth - self.x, at: "width")
        try JSONFields.check(self.height, in: 1...mapHeight - self.y, at: "height")
    }
}

/// The character that stands for a tile.
enum Mark: Character, CaseIterable {
    case grass = ".", water = "~", trees = "t", rubble = ":"
    case road = "+", bridge = "=", rail = "#", powerLine = "|", crossing = "x"
    case residential = "R", residentialEmpty = "r", commercial = "C", commercialEmpty = "c", industrial = "I", industrialEmpty = "i"
    case coalPlant = "P", nuclearPlant = "N", fireStation = "F", policeStation = "L", park = "K", hospital = "H", church = "U", smallBuilding = "B"
    case stadium = "S", seaport = "W", airport = "A"
    case fire = "*", flood = "%", radiation = "!"

    init(of city: CitySimulation, _ x: Int, _ y: Int) {
        let tile = city.map[x, y]
        if city.hazards.isBurning(x, y) { self = .fire; return }
        if city.hazards.isFlooded(x, y) { self = .flood; return }
        if city.hazards.isRadioactive(x, y) { self = .radiation; return }
        self = switch tile.use {
        case .none:
            switch tile.kind {
            case .grass: .grass
            case .water: .water
            case .trees: .trees
            case .rubble: .rubble
            }
        case .road: tile.isBridge ? .bridge : .road
        case .rail: .rail
        case .powerLine: .powerLine
        case .roadAcrossPowerLine, .roadDownPowerLine, .railAcrossRoad, .railDownRoad, .railAcrossPowerLine, .railDownPowerLine: .crossing
        case .residential: Self.isGrown(city.map, x, y) ? .residential : .residentialEmpty
        case .commercial: Self.isGrown(city.map, x, y) ? .commercial : .commercialEmpty
        case .industrial: Self.isGrown(city.map, x, y) ? .industrial : .industrialEmpty
        case .coalPowerPlant: .coalPlant
        case .nuclearPowerPlant: .nuclearPlant
        case .fireStation: .fireStation
        case .policeStation: .policeStation
        case .park: .park
        case .hospital: .hospital
        case .church: .church
        case .smallBuilding: .smallBuilding
        case .stadium: .stadium
        case .seaport: .seaport
        case .airport: .airport
        }
    }

    // A building's level is on its zone's centre, and a house on its own tile.
    private static func isGrown(_ map: TileMap, _ x: Int, _ y: Int) -> Bool {
        let center = map.centerOf(x, y)
        return map[x, y].hasHouse || map[center.x, center.y].development > 0
    }

    var meaning: String {
        switch self {
        case .grass: "grass"
        case .water: "water"
        case .trees: "trees"
        case .rubble: "rubble"
        case .road: "road"
        case .bridge: "bridge"
        case .rail: "rail"
        case .powerLine: "power line"
        case .crossing: "two of road, rail, and power line crossing"
        case .residential: "homes"
        case .residentialEmpty: "residential zone with nothing built"
        case .commercial: "shops and offices"
        case .commercialEmpty: "commercial zone with nothing built"
        case .industrial: "industry"
        case .industrialEmpty: "industrial zone with nothing built"
        case .coalPlant: "coal power plant"
        case .nuclearPlant: "nuclear power plant"
        case .fireStation: "fire station"
        case .policeStation: "police station"
        case .park: "park"
        case .hospital: "hospital"
        case .church: "church"
        case .smallBuilding: "small building, such as a solar panel"
        case .stadium: "stadium"
        case .seaport: "seaport"
        case .airport: "airport"
        case .fire: "on fire"
        case .flood: "flooded"
        case .radiation: "radioactive"
        }
    }
}
