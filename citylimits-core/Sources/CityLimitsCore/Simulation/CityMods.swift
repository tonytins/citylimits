/// What a mod adds that a city can use, by id.
public struct ModAdditions: Hashable, Sendable {
    public var zoneTypes: Set<String> = []
    public var buildings: Set<String> = []
    public var ordinances: Set<String> = []
    public var publicServices: Set<String> = []

    public init(zoneTypes: Set<String> = [], buildings: Set<String> = [], ordinances: Set<String> = [], publicServices: Set<String> = []) {
        (self.zoneTypes, self.buildings, self.ordinances, self.publicServices) = (zoneTypes, buildings, ordinances, publicServices)
    }

    /// What the game's own files add to what the engine has. With the files missing, it's still the
    /// game's, and not something a mod left that can be taken out of a city. Whatever the
    /// files add goes in here too.
    static let games = ModAdditions(
        buildings: ["tpaw-warehouse", CityDefinitions.solarPanel],
        ordinances: [
            "salesTax", "incomeTax", "legalizedGambling", "parkingFines", "neighbourhoodWatch", "smokeDetectors", "pollutionControls",
            "energyConservation", "tourismPromotion", "industrialPromotion",
        ])

    /// Everything there is in some definitions.
    init(in definitions: CityDefinitions) {
        self.init(
            zoneTypes: Set(definitions.zoneTypes.keys), buildings: Set(definitions.buildings.map(\.id)),
            ordinances: Set(definitions.ordinances.map(\.id)), publicServices: Set(definitions.publicServices.map(\.id)))
    }

    private static var kinds: [WritableKeyPath<ModAdditions, Set<String>>] { [\.zoneTypes, \.buildings, \.ordinances, \.publicServices] }

    public var isEmpty: Bool { Self.kinds.allSatisfy { self[keyPath: $0].isEmpty } }

    private func with(_ other: ModAdditions, _ combine: (Set<String>, Set<String>) -> Set<String>) -> ModAdditions {
        var result = self
        for kind in Self.kinds { result[keyPath: kind] = combine(self[keyPath: kind], other[keyPath: kind]) }
        return result
    }

    func union(_ other: ModAdditions) -> ModAdditions { with(other) { $0.union($1) } }
    func intersection(_ other: ModAdditions) -> ModAdditions { with(other) { $0.intersection($1) } }
    func subtracting(_ other: ModAdditions) -> ModAdditions { with(other) { $0.subtracting($1) } }
}

/// A mod a city has used, and what it adds. The city keeps it while the mod isn't installed.
struct CityMod: Hashable, Sendable {
    var id: String
    var name: String
    var version: String?
    var added = ModAdditions()
}

/// A mod that isn't installed, or is switched off, and what it left in a city.
public struct MissingMod: Hashable, Sendable {
    /// What a mod goes by when the city doesn't know which it was, as one saved before 1.0.500
    /// may not. No mod can have it as its id.
    public static let unknownID = "?"

    public var id: String
    /// Nil when the city doesn't know which mod it was.
    public var name: String?
    /// What's left of it, by id.
    public var left: ModAdditions
    /// How many of its zones and buildings stand.
    public var zones: Int
    public var buildings: Int
    /// Whether its script remembers something of the city, or has asked its mayor something.
    public var hasMemory = false
    /// How many effects of its are waiting for it.
    public var effects = 0
}

extension CitySimulation {
    /// The mods the city runs on, and those that are missing and left something in it.
    var mods: [CityMod] {
        let left = leftBehind
        let installed = definitions.mods.map { mod in
            var added = mod.added
            if let kept = keptMods.first(where: { $0.id == mod.id }) {
                // One that has dropped something since is still whose it was, unless another has it now.
                added = added.union(definitions.mods.reduce(kept.added) { $1.id == mod.id ? $0 : $0.subtracting($1.added) })
            }
            return CityMod(id: mod.id, name: mod.name, version: mod.version, added: added)
        }
        return installed + keptMods.filter { mod in !isInstalled(mod.id) && (!mod.added.intersection(left).isEmpty || hasMore(of: mod)) }
    }

    // Whether the city has something of a mod's that isn't one of its additions.
    func hasMore(of mod: CityMod) -> Bool {
        remembersScript(of: mod.id) || modEffects.contains { $0.mod == mod.id }
    }

    // Whether there's anything of a mod's script's own: what it remembers, or a question it has asked.
    private func remembersScript(of mod: String) -> Bool { scriptMemories[mod] != nil || modQuestions.contains { $0.mod == mod } }

    /// The mods that are missing and left something in the city, and last, what's left of any it
    /// doesn't know.
    public var missingMods: [MissingMod] { leftovers.filter { !isInstalled($0.id) } }

    /// What's in the city that its definitions don't have, by the mod it came from. An installed one
    /// is there too, if it has dropped something the city uses.
    var leftovers: [MissingMod] {
        var unclaimed = leftBehind
        guard !unclaimed.isEmpty || !scriptMemories.isEmpty || !modEffects.isEmpty || !modQuestions.isEmpty else { return [] }
        let standing = centresByType
        func entry(_ id: String, _ name: String?, _ left: ModAdditions) -> MissingMod {
            func count(_ ids: Set<String>, zones: Bool) -> Int { ids.reduce(0) { $0 + (standing[PlacedType(id: $1, isZone: zones)]?.count ?? 0) } }
            return MissingMod(
                id: id, name: name, left: left, zones: count(left.zoneTypes, zones: true), buildings: count(left.buildings, zones: false),
                hasMemory: !isInstalled(id) && remembersScript(of: id), effects: isInstalled(id) ? 0 : modEffects.count { $0.mod == id })
        }
        var leftovers: [MissingMod] = []
        for mod in mods {
            let left = mod.added.intersection(unclaimed), found = entry(mod.id, mod.name, left)
            guard !left.isEmpty || found.hasMemory || found.effects > 0 else { continue }
            unclaimed = unclaimed.subtracting(left)
            leftovers.append(found)
        }
        return unclaimed.isEmpty ? leftovers : leftovers + [entry(MissingMod.unknownID, nil, unclaimed)]
    }

    /// Keeps what a mod's script remembers, in place of what it did, or nothing for nil. It's text only
    /// the script's runner reads, and nothing in the city goes by it. The mod is one the city runs on.
    public func remember(_ memory: String?, forScriptOf mod: String) { scriptMemories[mod] = memory }

    private func isInstalled(_ id: String) -> Bool { definitions.mods.contains { $0.id == id } }

    private struct PlacedType: Hashable {
        let id: String
        let isZone: Bool
    }

    // The centres of the zones and buildings of a type, by the type.
    private var centresByType: [PlacedType: [(x: Int, y: Int)]] {
        var centres: [PlacedType: [(x: Int, y: Int)]] = [:]
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].isBuildingCenter {
                guard let id = map.typeID(map[x, y].type) else { continue }
                centres[PlacedType(id: id, isZone: map[x, y].use.isZone), default: []].append((x, y))
            }
        }
        return centres
    }

    // Everything in the city that its definitions don't have, and that isn't the game's own. What a service was paid this year isn't
    // in it, since that goes by itself when the year is settled.
    private var leftBehind: ModAdditions {
        let placed = centresByType.keys
        let refused = ordinances.turnedDown.filter { $0 != Petition.taxCutID }
        let used = ModAdditions(
            zoneTypes: Set(placed.filter(\.isZone).map(\.id)),
            buildings: Set(placed.filter { !$0.isZone }.map(\.id)).union(refused.compactMap(Petition.buildingID(ofDeal:))),
            ordinances: Set(ordinances.missing).union(ordinances.pickedLevels.keys).union(refused.filter { Petition.buildingID(ofDeal: $0) == nil }),
            publicServices: Set(budget.publicServiceFunding.keys))
        return used.subtracting(ModAdditions(in: definitions)).subtracting(.games)
    }

    /// Takes everything a missing mod left out of the city: its buildings are cleared to bare ground,
    /// its zones become the zones they stand on, and its ordinances, its funding, its effects, and what its
    /// script remembers and has asked are forgotten. An installed one is refused, since the city runs on it.
    func removeMod(_ id: String) -> CommandResult {
        guard let mod = missingMods.first(where: { $0.id == id }) else { return .refused(.modNotMissing) }
        // A building that's burning can't be cleared.
        guard disastersUnderWay.isEmpty else { return .refused(.disasterUnderWay) }
        for (type, centres) in centresByType {
            for (x, y) in centres {
                if type.isZone, mod.left.zoneTypes.contains(type.id) {
                    map.setState(x, y, map[x, y].typed(0))
                } else if !type.isZone, mod.left.buildings.contains(type.id) {
                    let size = map[x, y].use.footprint
                    for dy in -1..<(size - 1) {
                        for dx in -1..<(size - 1) where !hazards.isActive(x + dx, y + dy) { map.setState(x + dx, y + dy, .grass) }
                    }
                }
            }
        }
        ordinances.forget(mod.left.ordinances.union(mod.left.buildings.map(Petition.dealID)))
        for service in mod.left.publicServices { budget.publicServiceFunding[service] = nil }
        scriptMemories[id] = nil
        modEffects.removeAll { $0.mod == id }
        modQuestions.removeAll { $0.mod == id }
        keptMods.removeAll { $0.id == id }
        // What was built may have been cleared, so it can't be taken back.
        strokes.clear()
        return .done
    }
}
