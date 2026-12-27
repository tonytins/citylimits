import CityLimitsCore

/// What scripts may read of a city. The modding guide, docs/modding/scripts.md, lists it all. Mods go by these
/// names, so one that's here stays, and keeps its meaning.
extension CitySimulation {
    /// How the city stands on something: a condition's name, as petitions and the news have it, or one of
    /// a script's own. `mod` is the id of the script's mod.
    func reading(_ name: String, by mod: String) throws(FormatError) -> ScriptValue {
        switch name {
        case "name": return .string(self.name)
        case "year": return .integer(date.year)
        case "width": return .integer(map.width)
        case "height": return .integer(map.height)
        case "jobs": return .integer(demand.jobsPerHundred)
        case "leaving": return .integer(census.percentWhoLeft)
        default: break
        }
        if let condition = CityCondition(rawValue: name) {
            guard condition.isKnown(to: definitions) else { throw FormatError("'\(name)' isn't about a public service there is") }
            let standing = standing(on: condition)
            return condition.isYesOrNo ? .boolean(standing != 0) : .integer(standing)
        }
        guard let colon = name.firstIndex(of: ":") else { throw FormatError("there's no '\(name)' to read") }
        let id = String(name[name.index(after: colon)...])
        switch name[..<colon] {
        case "rating":
            guard let topic = RatingTopic(rawValue: id) else { throw FormatError("the mayor isn't rated on '\(id)'") }
            return .integer(ratingPoints(on: topic))
        case "ordinance":
            guard definitions.ordinance(id) != nil else { throw FormatError("there's no ordinance '\(id)'") }
            return .boolean(ordinances.isEnacted(id))
        case "level":
            guard definitions.ordinance(id) != nil else { throw FormatError("there's no ordinance '\(id)'") }
            return ordinances.choices(for: id).first(where: \.isPicked).map { .string($0.id) } ?? nil
        case "effect":
            return .boolean(modEffects.contains { $0.mod == mod && $0.id == id })
        case "setting":
            guard let value = definitions.mods.first(where: { $0.id == mod })?.settings[id] else { throw FormatError("the mod has no setting '\(id)'") }
            return [ModSetting.on, ModSetting.off].contains(value) ? .boolean(value == ModSetting.on) : .string(value)
        case "question":
            return .boolean(modQuestions.contains { $0.mod == mod && $0.id == id })
        case "unlocked":
            guard definitions.building(id) != nil || TileUse.allCases.contains(where: { UnlockSpec.name(of: $0) == id }) else { throw FormatError("there's nothing called '\(id)' to unlock") }
            return .boolean(isUnlocked(id))
        case "count":
            return .integer(try count(of: id))
        default:
            throw FormatError("there's no '\(name)' to read")
        }
    }

    // One of `BuiltKind`'s words counts everything of that kind, and an id the zones or buildings of that type.
    private func count(of name: String) throws(FormatError) -> Int {
        if let kind = BuiltKind(rawValue: name) {
            return countTiles { x, y in
                let state = map[x, y]
                guard !state.hasFootprint || state.isBuildingCenter, let on = BuiltKind.on(state.use, hasType: state.type > 0) else { return false }
                return on.what == kind || on.crosses == kind
            }
        }
        guard definitions.building(name) != nil || definitions.zoneTypes[name] != nil else { throw FormatError("there's nothing called '\(name)' to count") }
        guard let index = map.typeIDs.firstIndex(of: name) else { return 0 }
        return countTiles { x, y in map[x, y].type == index + 1 }
    }

    /// What's on a tile, or nil off the map.
    func tile(_ x: Int, _ y: Int) -> ScriptValue {
        guard map.contains(x, y) else { return nil }
        let state = map[x, y]
        var details: [ScriptValue.Key: ScriptValue] = ["ground": .string(state.kind.fileName.lowercased())]
        if hazards.isBurning(x, y) { details["hazard"] = "fire" }
        if hazards.isFlooded(x, y) { details["hazard"] = "flood" }
        if hazards.isRadioactive(x, y) { details["hazard"] = "radiation" }

        // What a zone or a building is, is kept on its centre.
        let center = map.centerState(x, y)
        if let on = BuiltKind.on(state.use, hasType: center.type > 0) {
            details["what"] = .string(on.what.rawValue)
            if let crosses = on.crosses { details["crosses"] = .string(crosses.rawValue) }
        }
        if state.hasFootprint {
            let place = map.centerOf(x, y)
            (details["x"], details["y"], details["powered"]) = (.integer(place.x), .integer(place.y), .boolean(center.powered))
            if let type = map.typeID(center.type) { details["type"] = .string(type) }
            if center.isZoned { details["level"] = .integer(center.development) }
        }
        return .table(details)
    }
}

/// What can stand on a tile, by the words the `build` order has for it, and two more for what a city puts up by itself.
enum BuiltKind: String, CaseIterable {
    case road = "Road"
    case rail = "Rail"
    case powerLine = "PowerLine"
    case park = "Park"
    case residential = "ZoneResidential"
    case commercial = "ZoneCommercial"
    case industrial = "ZoneIndustrial"
    case coalPowerPlant = "CoalPowerPlant"
    case nuclearPowerPlant = "NuclearPowerPlant"
    case fireStation = "FireStation"
    case policeStation = "PoliceStation"
    case stadium = "Stadium"
    case seaport = "Seaport"
    case airport = "Airport"
    /// One of the definitions' buildings, which has a type to say which.
    case building = "Building"
    case smallBuilding = "SmallBuilding"
    case hospital = "Hospital"
    case church = "Church"

    /// What's on a tile, and what that crosses, or nil for nothing. `hasType` is whether the building's centre is of a type.
    static func on(_ use: TileUse, hasType: Bool) -> (what: BuiltKind, crosses: BuiltKind?)? {
        switch use {
        case .none: nil
        case .road: (.road, nil)
        case .roadAcrossPowerLine, .roadDownPowerLine: (.road, .powerLine)
        case .rail: (.rail, nil)
        case .railAcrossRoad, .railDownRoad: (.rail, .road)
        case .railAcrossPowerLine, .railDownPowerLine: (.rail, .powerLine)
        case .powerLine: (.powerLine, nil)
        case .park: (.park, nil)
        case .residential: (.residential, nil)
        case .commercial: (.commercial, nil)
        case .industrial: (.industrial, nil)
        case .coalPowerPlant: (.coalPowerPlant, nil)
        case .nuclearPowerPlant: (.nuclearPowerPlant, nil)
        case .fireStation: (.fireStation, nil)
        case .policeStation: (.policeStation, nil)
        case .stadium: (.stadium, nil)
        case .seaport: (.seaport, nil)
        case .airport: (.airport, nil)
        // The definitions' buildings of the usual size stand on the city's own hospital.
        case .hospital: (hasType ? .building : .hospital, nil)
        case .smallBuilding: (.smallBuilding, nil)
        case .church: (.church, nil)
        }
    }
}
