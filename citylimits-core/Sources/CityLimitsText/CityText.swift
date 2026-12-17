import CityLimitsCore

// What the city says is found by the core's own names for it.
extension CityMessage: TextKey {
    public static let table = 19
}

extension HeadlineOccasion: TextKey {
    public static let table = HeadlineText.table
}

extension GameText {
    /// The ticker's headlines.
    public var headlines: Headlines {
        Headlines(
            flavour: lines(HeadlineText.flavour), populationMilestone: string(HeadlineText.populationMilestone),
            newYear: string(HeadlineText.newYear),
            reactive: Dictionary(uniqueKeysWithValues: HeadlineOccasion.allCases.map { ($0, lines($0)) }),
            stories: StoryText.allCases.map { lines($0) })
    }

    /// What FNN has to say of a region.
    public var regionHeadlines: RegionHeadlines {
        RegionHeadlines(
            founded: lines(RegionNewsText.founded), renamed: lines(RegionNewsText.renamed), milestone: lines(RegionNewsText.milestone),
            largest: lines(RegionNewsText.largest), flavour: lines(RegionNewsText.flavour), rivals: lines(RegionNewsText.rivals),
            mayorAway: lines(RegionNewsText.mayorAway))
    }

    /// A line for the tile readout: what is on a tile and how it's doing.
    public func readout(_ x: Int, _ y: Int, on map: TileMap, definitions: CityDefinitions, hazards: Hazards? = nil) -> String {
        if let hazards {
            if hazards.isBurning(x, y) { return string(TileText.burning) }
            if hazards.isFlooded(x, y) { return string(TileText.flooded) }
            if hazards.isRadioactive(x, y) { return string(TileText.radioactive) }
            if let owner = hazards.holeOwner(x, y) {
                if let part = part(of: map[owner.x, owner.y].use) { return string(TileText.damaged, string(part)) }
            }
        }

        let state = map[x, y]
        switch state.use {
        case .none: return string(ground(state.kind))
        case .road: return string(state.isBridge ? TileText.bridge : .road)
        case .rail: return string(state.isTunnel ? TileText.railTunnel : .rail)
        case .powerLine: return string(state.kind == .water ? TileText.powerLineUnderWater : .powerLine)
        case .roadAcrossPowerLine, .roadDownPowerLine: return string(TileText.roadAndPowerLine)
        case .railAcrossRoad, .railDownRoad: return string(TileText.railAndRoad)
        case .railAcrossPowerLine, .railDownPowerLine: return string(TileText.railAndPowerLine)
        case .park: return string(Parks.isWooded(x, y) ? TileText.woods : .fountain)
        case .hospital: return string(TileText.hospital)
        case .church: return string(TileText.church)
        case .coalPowerPlant, .nuclearPowerPlant: return definitions.plant(state.use).name
        case .fireStation, .policeStation: return definitions.service(state.use).name
        case .stadium, .seaport, .airport: return definitions.facility(state.use).name
        case .residential, .commercial, .industrial: return zone(x, y, on: map, definitions: definitions)
        }
    }

    private func zone(_ x: Int, _ y: Int, on map: TileMap, definitions: CityDefinitions) -> String {
        let center = map.centerOf(x, y)
        let state = map[center.x, center.y]
        let spec = definitions.zone(of: state, on: map)
        let population = spec.population(on: map, centerX: center.x, centerY: center.y)
        let growth =
            if state.development > 0 {
                string(TileText.zoneLevel, spec.name, state.development, spec.levels, population)
            } else if population == 1 {
                string(TileText.zoneWithHouse, spec.name)
            } else if population > 0 {
                string(TileText.zoneWithHouses, spec.name, population)
            } else {
                string(TileText.zoneEmpty, spec.name)
            }
        return state.powered ? growth : string(TileText.noPower, growth)
    }

    private func ground(_ kind: TileKind) -> TileText {
        switch kind {
        case .grass: .grass
        case .water: .water
        case .trees: .trees
        case .rubble: .rubble
        }
    }

    // What a damaged tile is part of, or nil for what takes up only one tile.
    private func part(of use: TileUse) -> TileText? {
        switch use {
        case .residential: .aResidentialZone
        case .commercial: .aCommercialZone
        case .industrial: .anIndustrialZone
        case .coalPowerPlant: .aCoalPowerPlant
        case .nuclearPowerPlant: .aNuclearPowerPlant
        case .fireStation: .aFireStation
        case .policeStation: .aPoliceStation
        case .hospital: .aHospital
        case .church: .aChurch
        case .stadium: .aStadium
        case .seaport: .aSeaport
        case .airport: .anAirport
        default: nil
        }
    }
}
