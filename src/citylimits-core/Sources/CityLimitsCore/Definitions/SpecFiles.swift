import Foundation

/// A spec file's name, its path within its folder, and its text.
public struct SpecFile: Hashable, Sendable {
    public var name: String
    public var text: String

    public init(_ name: String, _ text: String) {
        self.name = name
        self.text = text
    }
}

/// The spec files that change a city's definitions, as mods and the base game's `common/` folder
/// hold them: XML, `definitions` version 1. Each file lists only what it changes, and is checked
/// whole before anything is used.
public enum SpecFormat {
    public static let maxFileBytes = 1024 * 1024

    public static let maxStrength = 1000
    public static let maxReach = 8
    public static let maxPrice = 1_000_000
    /// The most a loan costs, in percent of it, and the longest it runs.
    public static let maxInterest = 1000
    public static let maxLoanYears = 100
    public static let maxPopulation = 100_000
    public static let maxCapacity = 1_000_000
    public static let maxInfluence = 255
    public static let maxOrdinanceMoney = 1000
    /// The most ordinances a city's definitions can hold, the game's and every mod's.
    public static let maxOrdinances = 64
    /// The most levels an ordinance has, its first among them, and what that one goes by, so no other can.
    public static let maxOrdinanceLevels = 5
    public static let baseLevelID = "base"
    /// The most buildings a city's definitions can hold, and the most one can earn or cost in a year.
    public static let maxBuildings = 64
    public static let maxBuildingMoney = 100_000
    /// The most tiles one building can power, so a map full of them still adds up to a number a save holds.
    public static let maxBuildingPower = 100_000
    /// The most public services a city's definitions can hold.
    public static let maxPublicServices = 8
    /// The most advisors, and topics between them, a city's definitions can hold.
    public static let maxAdvisors = 16
    public static let maxAdvisorTopics = 64
    /// The most opinions one advisor has: one for each ordinance there can be, and one for the rest.
    public static let maxOpinions = maxOrdinances + 1
    static let maxAsides = 16
    public static let maxPetitioners = 32
    public static let maxNeighbours = 128
    static let maxPetitionFires = 1000
    static let maxTrafficAverage = 1000
    static let maxPetitionPopulation = 10_000_000
    static let maxConditionFunds = 1_000_000_000
    static let maxConditionBuildings = 10_000
    /// The most news mods can have of their own between them, the conditions each can have, and how many headlines it can rest for.
    static let maxNews = 256
    static let maxNewsConditions = 8
    static let newsRests = 1...1000
    /// The most numbers a condition can be any of.
    static let maxConditionNumbers = 12
    /// What a petition's `when` says for an ordinance nobody asks for.
    static let noPetition = "never"
    /// The `when` of an `<unlock>` that takes a lock away.
    static let noLock = "always"
    /// The most conditions an unlock can have, and months in a row it can want them for.
    static let maxUnlockNeeds = 8
    static let unlockMonths = 1...120
    /// The longest the words on the town's sign can be, to fit on it.
    static let maxPlateLength = 40
    /// The most times a city is paid for growing.
    static let maxGrowthCash = 16
    static let maxGrant = 1000
    static let maxNameLength = 80
    static let maxDescriptionLength = 500
    /// The longest an ordinance's description or its petition's headline may be.
    static let maxLineLength = 120
    /// The longest an advisor's advice or introduction may be, to fit the window.
    static let maxSpeechLength = 400

    static let zoneIds: KeyValuePairs<String, TileUse> = ["residential": .residential, "commercial": .commercial, "industrial": .industrial]
    static let plantIds: KeyValuePairs<String, TileUse> = ["coal": .coalPowerPlant, "nuclear": .nuclearPowerPlant]
    static let serviceIds: KeyValuePairs<String, TileUse> = ["fire": .fireStation, "police": .policeStation]
    static let facilityIds: KeyValuePairs<String, TileUse> = ["stadium": .stadium, "seaport": .seaport, "airport": .airport]
    static let infrastructureIds = ["road", "bridge", "rail", "tunnel", "powerLine", "underwaterPowerLine", "park", "bulldozer", "clearing"]
    static let influenceEffects: KeyValuePairs<String, InfluenceEffect> = ["landValue": .landValue, "crime": .crime, "pollution": .pollution]
    static let ordinanceEffects: KeyValuePairs<String, OrdinanceEffect> = [
        "residentialDemand": .residentialDemand, "commercialDemand": .commercialDemand, "industrialDemand": .industrialDemand,
        "crime": .crime, "industrialPollution": .industrialPollution, "fires": .fires, "powerCapacity": .powerCapacity, "traffic": .traffic,
    ]

    static func use(_ id: String, in ids: KeyValuePairs<String, TileUse>) -> TileUse? { ids.first { $0.key == id }?.value }

    static func name(_ effect: InfluenceEffect) -> String { influenceEffects.first { $0.value == effect }!.key }
    static func name(_ effect: OrdinanceEffect) -> String { ordinanceEffects.first { $0.value == effect }!.key }

    /// A town's name, which goes on the map as a city's does.
    static func townName(_ name: String, at place: String) throws(FormatError) -> String {
        guard CitySimulation.isValidName(name) else { throw FormatError("\(place): needs 1 to \(NeighbourSpec.maxNameLength) characters, not \(name.count).") }
        return name
    }

    /// The id a zone, plant, service, or facility is named by in spec files.
    static func id(of use: TileUse) -> String? {
        [zoneIds, plantIds, serviceIds, facilityIds].lazy.compactMap { ids in ids.first { $0.value == use }?.key }.first
    }

    // How far each ordinance effect may go, in its own units: demand as far as it reaches, crime
    // its map's range, and percents from none of it to ten times as much.
    static func range(of effect: OrdinanceEffect) -> ClosedRange<Int> {
        switch effect {
        case .residentialDemand, .commercialDemand, .industrialDemand: -2000...2000
        case .crime: -CityMaps.mostCrime...CityMaps.mostCrime
        // An ordinance can stop fires breaking out, but not start more.
        case .fires: -100...0
        default: -100...900
        }
    }

    /// Whether an id can name an ordinance, an advisor, or a topic: 1 to 64 letters and digits, starting with a letter, as
    /// `salesTax` does.
    public static func isValidOrdinanceId(_ id: String) -> Bool {
        guard (1...64).contains(id.utf8.count), let first = id.utf8.first, isLetter(first) else { return false }
        return id.utf8.allSatisfy { isLetter($0) || (0x30...0x39).contains($0) }
    }

    private static func isLetter(_ byte: UInt8) -> Bool { (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte) }

    /// Words the game shows on a line: any run of space or line break in them is one space.
    static func line(_ text: String, atMost most: Int, at path: String) throws(FormatError) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard (1...most).contains(line.count) else { throw FormatError("\(path): needs 1 to \(most) characters, not \(line.count).") }
        return line
    }

    /// What somebody says, each paragraph on one line, with a blank line between them.
    static func speech(_ text: String, at path: String) throws(FormatError) -> String {
        var paragraphs: [[Substring]] = [[]]
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace)
            if words.isEmpty { paragraphs.append([]) } else { paragraphs[paragraphs.count - 1] += words }
        }
        let speech = paragraphs.filter { !$0.isEmpty }.map { $0.joined(separator: " ") }.joined(separator: "\n\n")
        guard (1...maxSpeechLength).contains(speech.count) else { throw FormatError("\(path): needs 1 to \(maxSpeechLength) characters, not \(speech.count).") }
        return speech
    }

    /// Whether an id can name a public service: a mod's, with a letter in it, as `funding` has numbers where the id goes.
    static func isValidPublicServiceId(_ id: String) -> Bool { isValidId(id) && id.utf8.contains(where: isLetter) }

    /// Whether an id can name a mod or a scenario: lowercase letters, digits, and single hyphens.
    public static func isValidId(_ id: String) -> Bool {
        guard (1...64).contains(id.utf8.count) else { return false }
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        return parts.allSatisfy { part in !part.isEmpty && part.utf8.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) } }
    }
}

extension OrdinanceEffect {
    /// One by its name in spec files, such as `crime`.
    public init?(name: String) {
        guard let effect = SpecFormat.ordinanceEffects.first(where: { $0.key == name })?.value else { return nil }
        self = effect
    }

    /// Their names, for telling a modder.
    public static var names: [String] { SpecFormat.ordinanceEffects.map(\.key) }
}

extension AdvisorSpec {
    /// Gives them words on an ordinance, in place of any they had on it.
    mutating func think(_ words: String, of ordinance: String?, at place: String) throws(FormatError) {
        if let index = opinions.firstIndex(where: { $0.ordinance == ordinance }) {
            opinions[index].words = words
            return
        }
        guard opinions.count < SpecFormat.maxOpinions else {
            throw FormatError("\(place): '\(id)' has \(SpecFormat.maxOpinions) opinions, the most there can be.")
        }
        opinions.append(Opinion(ordinance: ordinance, words: words))
    }

    /// Gives them an aside, in place of any they had by its id.
    mutating func mention(_ words: String, as id: String, at place: String) throws(FormatError) {
        if let index = asides.firstIndex(where: { $0.id == id }) {
            asides[index].words = words
            return
        }
        guard asides.count < SpecFormat.maxAsides else {
            throw FormatError("\(place): '\(self.id)' has \(SpecFormat.maxAsides) asides, the most there can be.")
        }
        asides.append(Aside(id: id, words: words))
    }
}

extension CityDefinitions {
    /// These definitions with spec files applied in order, each change on top of the last. The
    /// files are checked whole: the first problem refuses them all, saying which file and where.
    /// Zone types' art is named by its path within `folder`, the mod's own.
    public func applying(_ files: [SpecFile], folder: URL? = nil) throws(FormatError) -> CityDefinitions {
        var result = self
        // Every file's public services first, or a building in buildings.xml couldn't provide one from services.xml.
        let servicesFirst = files.filter { $0.text.contains("<publicService") }
        for (file, onlyServices) in servicesFirst.map({ ($0, true) }) + files.map({ ($0, false) }) {
            do throws(FormatError) {
                try result.apply(file, folder: folder, onlyServices: onlyServices)
            } catch {
                throw FormatError("\(file.name): \(error.message)")
            }
        }
        return result
    }

    private mutating func apply(_ file: SpecFile, folder: URL?, onlyServices: Bool = false) throws(FormatError) {
        guard file.text.utf8.count <= SpecFormat.maxFileBytes else {
            throw FormatError("the file is \(file.text.utf8.count) bytes; the most is \(SpecFormat.maxFileBytes).")
        }
        let ignored = IgnoredParts()
        var root = try XMLFields.root(XMLTag.parse(file.text), "definitions", ignored: ignored)
        if onlyServices { return try applyPublicServices(root.elements("publicService")) }
        // The ticker's part isn't a definition, and is read apart, by `ModTicker`.
        _ = root.elements("ticker")
        try apply(&root, folder: folder)
        ignored.log(folder.map { "\($0.lastPathComponent)/\(file.name)" } ?? file.name)
    }

    /// Applies a `<definitions>` element: a mod's file, or the one inside a scenario.
    mutating func apply(_ root: inout XMLFields, folder: URL?) throws(FormatError) {
        try applyZones(root.elements("zone"))
        // After the zones, so a zone type takes its core zone's values as this file leaves them.
        try applyZoneTypes(root.elements("zoneType"), folder: folder)
        try applyPlants(root.elements("plant"))
        try applyServices(root.elements("service"))
        try applyFacilities(root.elements("facility"))
        // The public services first, so a building can provide one this file adds.
        try applyPublicServices(root.elements("publicService"))
        try applyBuildings(root.elements("building"), folder: folder)
        try applyInfrastructure(root.elements("infrastructure"))
        try applyOrdinances(root.elements("ordinance"))
        // The advisors first, so a topic can go to one this file adds.
        try applyAdvisors(root.elements("advisor"), folder: folder)
        try applyTopics(root.elements("topic"))
        try applyPetitioners(root.elements("petitioner"), folder: folder)
        try applyNeighbours(root.elements("neighbour"), folder: folder)
        if var economy = try root.object("economy") {
            try applyEconomy(&economy)
            economy.finish()
        }
        root.finish()
        try checkConditions()
    }

    // What waits for a public service's cover would wait for ever, or never stop, with no such service.
    private func checkConditions() throws(FormatError) {
        var used: [(what: String, condition: CityCondition?)] = ordinances.map { ("ordinance '\($0.id)'", $0.petition?.condition) }
        used.append(("the tax cut", economy.taxCut?.condition))
        used += buildings.map { ("building '\($0.id)'", $0.deal?.petition.condition) }
        for (name, unlock) in unlocks.sorted(by: { $0.key < $1.key }) { used += unlock.needs.map { ("the unlock of '\(name)'", $0.condition) } }
        used += advisorTopics.map { ("topic '\($0.id)'", $0.condition) }
        used += petitioners.map { ("petitioner '\($0.id)'", $0.issue) }
        let notes = zones.values.map { ($0.id, $0.notes) } + zoneTypes.values.map { ($0.id, $0.notes) } + plants.values.map { ($0.id, $0.notes) }
            + services.values.map { ($0.id, $0.notes) } + facilities.values.map { ($0.id, $0.notes) } + buildings.map { ($0.id, $0.notes) }
            + infrastructure.notes.map { ($0.key, $0.value) }
        for (id, notes) in notes.sorted(by: { $0.0 < $1.0 }) {
            for reading in notes.readings {
                if case .city(let condition) = reading.source { used.append(("a reading of '\(id)'", condition)) }
            }
        }
        for (what, condition) in used {
            guard let condition, !condition.isKnown(to: self) else { continue }
            throw FormatError("\(what): '\(condition.rawValue)' isn't about a public service there is.")
        }
    }

    // Each entry names what it changes by id, once a file.
    private static func each<Key: Hashable>(
        _ entries: [XMLFields], ids: (inout XMLFields) throws(FormatError) -> Key, change: (inout XMLFields, Key) throws(FormatError) -> Void
    ) throws(FormatError) {
        var seen = Set<Key>()
        for var entry in entries {
            let key = try ids(&entry)
            guard seen.insert(key).inserted else {
                throw FormatError("\(entry.at("id")): '\(entry.string("id") ?? "")' is defined twice.")
            }
            try change(&entry, key)
            entry.finish()
        }
    }

    private static func use(_ entry: inout XMLFields, in ids: KeyValuePairs<String, TileUse>) throws(FormatError) -> TileUse {
        let id = try entry.requiredString("id")
        guard let use = ids.first(where: { $0.key == id })?.value else {
            throw FormatError("\(entry.at("id")): '\(id)' is not one of \(ids.map(\.key).joined(separator: ", ")).")
        }
        return use
    }

    private static func name(_ entry: inout XMLFields) throws(FormatError) -> String? { try entry.shortText("name") }

    private static func price(_ entry: inout XMLFields, _ key: String = "price") throws(FormatError) -> Int? {
        try entry.int(key, in: 0...SpecFormat.maxPrice)
    }

    private mutating func applyZones(_ entries: [XMLFields]) throws(FormatError) {
        var zones = self.zones
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) in try Self.use(&entry, in: SpecFormat.zoneIds) }) {
            (entry: inout XMLFields, use: TileUse) throws(FormatError) in
            try Self.change(&zones[use]!, &entry)
        }
        self.zones = zones
    }

    // A zone or a zone type's name and numbers, each changed only when the entry gives it.
    private static func change(_ zone: inout ZoneSpec, _ entry: inout XMLFields) throws(FormatError) {
        if entry.has("valueClasses") {
            throw FormatError("\(entry.at("valueClasses")): a mod can't change it, because each class needs its own drawings.")
        }
        if let name = try name(&entry) { zone.name = name }
        if let price = try price(&entry) { zone.price = price }
        if let populations = try entry.ints("populations", in: 0...SpecFormat.maxPopulation) {
            // The number of levels is fixed by the drawings: the base game sets it, and a mod must keep it.
            guard populations.count == zone.levels else {
                throw FormatError("\(entry.at("populations")): needs \(zone.levels) levels, one for each building drawing, not \(populations.count).")
            }
            zone.populations = populations
        }
        if let houses = try entry.int("houses", in: 0...(ZoneLayout.parts - 1)) {
            // Single houses stand on a zone's outer tiles, and only residential zones have their drawings.
            guard houses == 0 || zone.use == .residential else {
                throw FormatError("\(entry.at("houses")): only a residential zone grows single houses.")
            }
            zone.houses = houses
        }
        if let trips = entry.strings("trips") {
            // A trip has to be looking for something: one to three different kinds of zone.
            guard !trips.isEmpty else { throw FormatError("\(entry.at("trips")): needs at least one kind of zone to go to.") }
            var uses: [TileUse] = []
            for (index, id) in trips.enumerated() {
                guard let tripUse = SpecFormat.zoneIds.first(where: { $0.key == id })?.value else {
                    throw FormatError("\(entry.at("trips"))[\(index)]: '\(id)' is not one of residential, commercial, industrial.")
                }
                guard !uses.contains(tripUse) else { throw FormatError("\(entry.at("trips"))[\(index)]: '\(id)' is listed twice.") }
                uses.append(tripUse)
            }
            zone.tripsTo = uses
        }
        try zone.notes.change(&entry, levels: zone.levels)
    }

    // Each zone type starts as its core zone and changes what it lists. One with the id of a zone
    // type an earlier file added takes its place whole.
    private mutating func applyZoneTypes(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var types: [ZoneSpec] = []
        let zones = self.zones
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) -> String in
            let id = try Self.hyphenatedId(&entry)
            guard !SpecFormat.zoneIds.contains(where: { $0.key == id }) else {
                throw FormatError("\(entry.at("id")): '\(id)' is a core zone, which <zone> changes.")
            }
            return id
        }) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let on = try entry.requiredString("on")
            guard let use = SpecFormat.zoneIds.first(where: { $0.key == on })?.value, var type = zones[use] else {
                throw FormatError("\(entry.at("on")): '\(on)' is not one of residential, commercial, industrial.")
            }
            type.id = id
            // What's said of the core zone is about that zone, so a type starts with nothing said.
            type.notes = PlaceNotes()
            guard entry.has("name") else { throw FormatError("\(entry.at("name")): is required.") }
            try Self.change(&type, &entry)
            if var art = try entry.object("art") {
                type.drawings = try Self.artFile(&art, "drawings", folder)
                type.icon = try Self.artFile(&art, "icon", folder)
                type.selectedIcon = try Self.artFile(&art, "selectedIcon", folder)
                guard type.selectedIcon == nil || type.icon != nil else {
                    throw FormatError("\(art.at("selectedIcon")): needs an icon to go with it.")
                }
                art.finish()
            }
            types.append(type)
        }
        for type in types { try setZoneType(type) }
    }

    // An art file, named by its path within the folder the definitions came from. Whether it's
    // there, and the right size, is found out when a city opens.
    private static func artFile(_ art: inout XMLFields, _ key: String, _ folder: URL?) throws(FormatError) -> String? {
        guard let path = art.string(key) else { return nil }
        guard let folder else { throw FormatError("\(art.at(key)): only definitions read from a file can name art.") }
        guard let file = folder.file(within: path) else {
            throw FormatError("\(art.at(key)): '\(path)' needs to be a file in the same folder, or in a folder within it.")
        }
        return file.path
    }

    private mutating func applyPlants(_ entries: [XMLFields]) throws(FormatError) {
        var plants = self.plants, unlocks = self.unlocks
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) in try Self.use(&entry, in: SpecFormat.plantIds) }) {
            (entry: inout XMLFields, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { plants[use]!.name = name }
            if let price = try Self.price(&entry) { plants[use]!.price = price }
            if let upkeep = try Self.price(&entry, "upkeep") { plants[use]!.upkeep = upkeep }
            if let capacity = try entry.int("capacity", in: 1...SpecFormat.maxCapacity) { plants[use]!.capacity = capacity }
            try Self.change(&entry, of: UnlockSpec.name(of: use)!, in: &unlocks)
            try plants[use]!.notes.change(&entry)
        }
        (self.plants, self.unlocks) = (plants, unlocks)
    }

    private mutating func applyServices(_ entries: [XMLFields]) throws(FormatError) {
        var services = self.services, unlocks = self.unlocks
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) in try Self.use(&entry, in: SpecFormat.serviceIds) }) {
            (entry: inout XMLFields, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { services[use]!.name = name }
            if let price = try Self.price(&entry) { services[use]!.price = price }
            if let upkeep = try Self.price(&entry, "upkeep") { services[use]!.upkeep = upkeep }
            if let strength = try entry.int("strength", in: 0...SpecFormat.maxStrength) { services[use]!.strength = strength }
            if let reach = try entry.int("reach", in: 0...SpecFormat.maxReach) { services[use]!.reach = reach }
            try Self.change(&entry, of: UnlockSpec.name(of: use)!, in: &unlocks)
            try services[use]!.notes.change(&entry)
        }
        (self.services, self.unlocks) = (services, unlocks)
    }

    private mutating func applyFacilities(_ entries: [XMLFields]) throws(FormatError) {
        var facilities = self.facilities, unlocks = self.unlocks
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) in try Self.use(&entry, in: SpecFormat.facilityIds) }) {
            (entry: inout XMLFields, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { facilities[use]!.name = name }
            if let price = try Self.price(&entry) { facilities[use]!.price = price }
            if let upkeep = try Self.price(&entry, "upkeep") { facilities[use]!.upkeep = upkeep }
            if let cap = try entry.int("demandCap", in: 0...SpecFormat.maxPopulation) { facilities[use]!.demandCap = cap }
            if let pollution = try entry.int("pollution", in: 0...CityMaps.mostPollution) { facilities[use]!.pollution = pollution }
            if let influences = try Self.influences(&entry) { facilities[use]!.influences = influences }
            try Self.change(&entry, of: UnlockSpec.name(of: use)!, in: &unlocks)
            try facilities[use]!.notes.change(&entry)
        }
        (self.facilities, self.unlocks) = (facilities, unlocks)
    }

    private static func hyphenatedId(_ entry: inout XMLFields) throws(FormatError) -> String {
        let id = try entry.requiredString("id")
        guard SpecFormat.isValidId(id) else {
            throw FormatError("\(entry.at("id")): '\(id)' needs to be lowercase letters, digits, and single hyphens.")
        }
        return id
    }

    // Given influences replace a building's own whole; an empty list clears them.
    private static func influences(_ entry: inout XMLFields) throws(FormatError) -> [InfluenceSpec]? {
        guard let items = try entry.entries("influences", of: "influence") else { return nil }
        var influences: [InfluenceSpec] = []
        for var influence in items {
            let name = try influence.requiredString("effect")
            guard let effect = SpecFormat.influenceEffects.first(where: { $0.key == name })?.value else {
                throw FormatError("\(influence.at("effect")): '\(name)' is not one of landValue, crime, pollution.")
            }
            guard !influences.contains(where: { $0.effect == effect }) else {
                throw FormatError("\(influence.at("effect")): '\(name)' is given twice.")
            }
            let strength = try influence.requiredInt("strength", in: -SpecFormat.maxInfluence...SpecFormat.maxInfluence)
            let reach = try influence.requiredInt("reach", in: 0...SpecFormat.maxReach)
            influence.finish()
            influences.append(InfluenceSpec(effect: effect, strength: strength, reach: reach))
        }
        return influences
    }

    // One the definitions have is changed by what an entry gives. One they don't is added, and needs
    // a name.
    private mutating func applyPublicServices(_ entries: [XMLFields]) throws(FormatError) {
        var services = publicServices
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) -> String in
            let id = try Self.hyphenatedId(&entry)
            guard SpecFormat.isValidPublicServiceId(id) else { throw FormatError("\(entry.at("id")): '\(id)' needs a letter.") }
            guard SpecFormat.use(id, in: SpecFormat.serviceIds) == nil else {
                throw FormatError("\(entry.at("id")): '\(id)' is one of the game's own, which <service> changes.")
            }
            return id
        }) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let name = try Self.name(&entry)
            let expectedFrom = try entry.int("expectedFrom", in: 0...SpecFormat.maxPetitionPopulation)
            if let index = services.firstIndex(where: { $0.id == id }) {
                if let name { services[index].name = name }
                if let expectedFrom { services[index].expectedFrom = expectedFrom }
                return
            }
            guard let name else { throw FormatError("\(entry.at("id")): '\(id)' isn't a public service yet. A new one needs a name.") }
            guard services.count < SpecFormat.maxPublicServices else {
                throw FormatError("\(entry.at("id")): '\(id)' would be public service \(services.count + 1); the most is \(SpecFormat.maxPublicServices).")
            }
            services.append(PublicServiceSpec(id: id, name: name, expectedFrom: expectedFrom))
        }
        publicServices = services
    }

    // What's given replaces the whole, and an empty <provides/> takes it away. Nil when an entry has
    // none, which leaves it as it is.
    private func provided(_ entry: inout XMLFields) throws(FormatError) -> ProvidedService?? {
        guard var fields = try entry.object("provides") else { return nil }
        let service = fields.string("service")
        let strength = try fields.int("strength", in: 0...SpecFormat.maxStrength), reach = try fields.int("reach", in: 0...SpecFormat.maxReach)
        fields.finish()
        guard let service else {
            guard strength == nil, reach == nil else { throw FormatError("\(fields.at("service")): is required.") }
            return .some(nil)
        }
        guard publicService(service) != nil else { throw FormatError("\(fields.at("service")): '\(service)' isn't a public service.") }
        var provided = ProvidedService(service: service)
        if let strength { provided.strength = strength }
        if let reach { provided.reach = reach }
        return provided
    }

    // A building the definitions have is changed by what an entry gives. One they don't is added,
    // and needs a name.
    private mutating func applyBuildings(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var buildings = self.buildings, unlocks = self.unlocks
        let definitions = self
        try Self.each(entries, ids: Self.hyphenatedId) { (entry: inout XMLFields, id: String) throws(FormatError) in
            // Said each time, so a building of another size is refused by a version without them
            // rather than placed at the wrong one.
            let on = try entry.requiredString("on")
            guard let standsOn = TileUse.allCases.first(where: { $0.holdsBuildings && "\($0)" == on }) else {
                let known = TileUse.allCases.filter(\.holdsBuildings).map { "\($0)" }.joined(separator: " or ")
                throw FormatError("\(entry.at("on")): '\(on)' is not \(known), all a building can stand on.")
            }
            let name = try Self.name(&entry)
            let known = buildings.firstIndex { $0.id == id }
            guard var building = known.map({ buildings[$0] }) ?? name.map({ BuildingSpec(id: id, name: $0, standsOn: standsOn) }) else {
                throw FormatError("\(entry.at("id")): '\(id)' isn't a building yet. A new one needs a name.")
            }
            guard building.standsOn == standsOn else {
                throw FormatError("\(entry.at("on")): '\(id)' stands on \(building.standsOn), and can't change.")
            }
            if let name { building.name = name }
            if let price = try Self.price(&entry) { building.price = price }
            if let power = try entry.int("power", in: 0...SpecFormat.maxBuildingPower) { building.power = power }
            if let money = try entry.int("money", in: -SpecFormat.maxBuildingMoney...SpecFormat.maxBuildingMoney) { building.money = money }
            if let influences = try Self.influences(&entry) { building.influences = influences }
            if let provides = try definitions.provided(&entry) { building.provides = provides }
            if let deal = try Self.deal(&entry) { building.deal = deal }
            // Its art replaces what it had, and an empty <art/> takes it away.
            if var art = try entry.object("art") {
                building.drawing = try Self.artFile(&art, "drawings", folder)
                art.finish()
            }
            try Self.change(&entry, of: id, in: &unlocks)
            try building.notes.change(&entry)
            guard let known else {
                guard buildings.count < SpecFormat.maxBuildings else {
                    throw FormatError("\(entry.at("id")): '\(id)' would be building \(buildings.count + 1); the most is \(SpecFormat.maxBuildings).")
                }
                buildings.append(building)
                return
            }
            buildings[known] = building
        }
        (self.buildings, self.unlocks) = (buildings, unlocks)
    }

    // A given unlock replaces the whole of what a building took, under its name in `unlocks`. An entry with none
    // leaves it as it is.
    private static func change(_ entry: inout XMLFields, of name: String, in unlocks: inout [String: UnlockSpec]) throws(FormatError) {
        guard var fields = try entry.object("unlock") else { return }
        if try fields.requiredString("when") == SpecFormat.noLock {
            fields.finish()
            unlocks[name] = nil
            return
        }
        var needs = [try condition(&fields, or: [SpecFormat.noLock])]
        for var and in fields.elements("and") {
            needs.append(try condition(&and))
            and.finish()
        }
        guard needs.count <= SpecFormat.maxUnlockNeeds else {
            throw FormatError("\(fields.path): has \(needs.count) conditions; the most is \(SpecFormat.maxUnlockNeeds).")
        }
        let months = try fields.int("months", in: SpecFormat.unlockMonths) ?? 1
        var plate: String?
        if let words = fields.string("plate") { plate = try SpecFormat.line(words, atMost: SpecFormat.maxPlateLength, at: fields.at("plate")) }
        let isReward = try fields.bool("reward") ?? false
        fields.finish()
        unlocks[name] = UnlockSpec(needs: needs.map { .init($0.condition, $0.limit) }, months: months, plate: plate, isReward: isReward)
    }

    // A given deal replaces the whole. Nil when an entry has none, which leaves it as it is, and a
    // nil one inside when nobody offers it.
    private static func deal(_ entry: inout XMLFields) throws(FormatError) -> DealSpec?? {
        guard var fields = try entry.object("deal") else { return nil }
        let petitioner = try fields.string("petitioner").map { (id: String) throws(FormatError) in try validId(id, at: fields.at("petitioner")) }
        let fee = try fields.requiredInt("fee", in: 0...SpecFormat.maxPrice)
        let rating = try fields.int("rating", in: -MayorRating.mostDisliked...0) ?? 0
        guard let petition = try Self.petition(&fields) else { throw FormatError("\(fields.path): needs a petition, for when it's offered.") }
        fields.finish()
        return .some(petition.map { DealSpec(petitioner: petitioner, fee: fee, rating: rating, petition: $0) })
    }

    private mutating func applyInfrastructure(_ entries: [XMLFields]) throws(FormatError) {
        var infrastructure = self.infrastructure
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) -> String in
            let id = try entry.requiredString("id")
            guard SpecFormat.infrastructureIds.contains(id) else {
                throw FormatError("\(entry.at("id")): '\(id)' is not one of \(SpecFormat.infrastructureIds.joined(separator: ", ")).")
            }
            return id
        }) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let price = try Self.price(&entry)
            let upkeep = try Self.price(&entry, "upkeep")
            let carries = try entry.bool("carriesPower")
            var notes = infrastructure.notes[id] ?? PlaceNotes()
            if try notes.change(&entry) {
                guard !SpecFormat.infrastructureWithoutNotes.contains(id) else {
                    throw FormatError("\(entry.path): \(id) isn't a place in the city, so it takes no description or readings.")
                }
                infrastructure.notes[id] = notes == PlaceNotes() ? nil : notes
            } else if price == nil && upkeep == nil && carries == nil {
                let own = id == "road" || id == "rail" ? ", carriesPower" : id == "park" ? ", upkeep" : ""
                throw FormatError("\(entry.path): needs a price\(own), a description, or readings.")
            }
            if let upkeep {
                guard id == "park" else { throw FormatError("\(entry.at("upkeep")): only a park's can be set, not \(id)'s.") }
                infrastructure.parkUpkeep = upkeep
            }
            if let price {
                switch id {
                case "road": infrastructure.road = price
                case "bridge": infrastructure.bridge = price
                case "rail": infrastructure.rail = price
                case "tunnel": infrastructure.tunnel = price
                case "powerLine": infrastructure.powerLine = price
                case "underwaterPowerLine": infrastructure.underwaterPowerLine = price
                case "park": infrastructure.park = price
                case "bulldozer": infrastructure.bulldozer = price
                default: infrastructure.clearing = price
                }
            }
            if let carries {
                switch id {
                case "road": infrastructure.roadCarriesPower = carries
                case "rail": infrastructure.railCarriesPower = carries
                default: throw FormatError("\(entry.at("carriesPower")): only road and rail may carry power this way, not \(id).")
                }
            }
        }
        self.infrastructure = infrastructure
    }

    private mutating func applyEconomy(_ fields: inout XMLFields) throws(FormatError) {
        if let funds = try fields.int("startingFunds", in: 0...SpecFormat.maxPrice) { economy.startingFunds = funds }
        if let rate = try fields.int("taxRate", in: 0...CityBudget.maxTaxRate) { economy.taxRate = rate }
        if let taxCut = try Self.petition(&fields, "taxCut") { economy.taxCut = taxCut }
        try Self.each(fields.elements("lender"), ids: { (entry: inout XMLFields) throws(FormatError) in try entry.requiredString("id") }) {
            (entry: inout XMLFields, id: String) throws(FormatError) in
            guard let index = economy.lenders.firstIndex(where: { $0.id == id }) else {
                throw FormatError("\(entry.at("id")): '\(id)' is not one of \(economy.lenders.map(\.id).joined(separator: ", ")).")
            }
            if let name = try Self.name(&entry) { economy.lenders[index].name = name }
            if let amount = try entry.int("amount", in: 1...SpecFormat.maxPrice) { economy.lenders[index].amount = amount }
            if let interest = try entry.int("interest", in: 0...SpecFormat.maxInterest) { economy.lenders[index].interest = interest }
            if let years = try entry.int("years", in: 1...SpecFormat.maxLoanYears) { economy.lenders[index].years = years }
        }
        // Each goes by its people, and no money takes one away.
        var cash = Dictionary(uniqueKeysWithValues: economy.growthCash.map { ($0.people, $0.money) })
        try Self.each(fields.elements("growthCash"), ids: { (entry: inout XMLFields) throws(FormatError) in
            "\(try entry.requiredInt("people", in: 1...SpecFormat.maxPetitionPopulation))"
        }) { (entry: inout XMLFields, people: String) throws(FormatError) in
            let money = try entry.requiredInt("money", in: 0...SpecFormat.maxPrice)
            cash[Int(people)!] = money == 0 ? nil : money
        }
        guard cash.count <= SpecFormat.maxGrowthCash else { throw FormatError("\(fields.path): has \(cash.count) of <growthCash>; the most is \(SpecFormat.maxGrowthCash).") }
        economy.growthCash = cash.sorted { $0.key < $1.key }.map { GrowthCash(people: $0.key, money: $0.value) }
        // What an entry leaves out stays as it was, and no money takes the grant away.
        if var entry = try fields.object("grant") {
            let rating = try entry.int("rating", in: MayorRating.range) ?? economy.grant?.rating
            let money = try entry.int("money", in: 0...SpecFormat.maxGrant) ?? economy.grant?.money
            guard let money else { throw FormatError("\(entry.at("money")): is required.") }
            if money == 0 {
                economy.grant = nil
            } else {
                guard let rating else { throw FormatError("\(entry.at("rating")): is required.") }
                economy.grant = RatingGrant(rating: rating, money: money)
            }
            entry.finish()
        }
    }

    // An ordinance the definitions have is changed by what an entry gives. One they don't is added,
    // and needs a name and a category, so a misspelt id is refused rather than taken for a new one.
    private mutating func applyOrdinances(_ entries: [XMLFields]) throws(FormatError) {
        var ordinances = self.ordinances
        try Self.each(entries, ids: Self.id) { (entry: inout XMLFields, id: String) throws(FormatError) in
            guard id != Petition.taxCutID else { throw FormatError("\(entry.at("id")): '\(id)' is what a tax cut goes by, so no ordinance can have it.") }
            let name = try Self.name(&entry)
            let category = try Self.category(&entry)
            let money = try Self.ordinanceMoney(&entry)
            let effects = try Self.ordinanceEffects(&entry)
            let levels = try Self.ordinanceLevels(&entry)
            let petition = try Self.petition(&entry)
            let description = try entry.lineOfText("description")
            if let index = ordinances.firstIndex(where: { $0.id == id }) {
                if let name { ordinances[index].name = name }
                if let category { ordinances[index].category = category }
                if let money { ordinances[index].money = money }
                if let effects { ordinances[index].effects = effects }
                // Levels are measured from the numbers they came with, so they go when those change.
                if let levels { ordinances[index].levels = levels } else if money != nil || effects != nil { ordinances[index].levels = nil }
                if let petition { ordinances[index].petition = petition }
                if let description { ordinances[index].description = description }
                return
            }
            guard let name, let category else {
                throw FormatError("\(entry.at("id")): '\(id)' isn't an ordinance yet. A new one needs a name and a category.")
            }
            guard ordinances.count < SpecFormat.maxOrdinances else {
                throw FormatError("\(entry.at("id")): '\(id)' would be ordinance \(ordinances.count + 1); the most is \(SpecFormat.maxOrdinances).")
            }
            ordinances.append(OrdinanceSpec(
                id: id, name: name, money: money ?? 0, effects: effects ?? [:], category: category, description: description, petition: petition ?? nil,
                levels: levels ?? nil))
        }
        self.ordinances = ordinances
    }

    private static func id(_ entry: inout XMLFields) throws(FormatError) -> String { try validId(try entry.requiredString("id"), at: entry.at("id")) }

    static func validId(_ id: String, at place: String) throws(FormatError) -> String {
        guard SpecFormat.isValidOrdinanceId(id) else {
            throw FormatError("\(place): '\(id)' needs 1 to 64 letters and digits, starting with a letter.")
        }
        return id
    }

    // An advisor the definitions have is changed by what an entry gives. One they don't is added,
    // and needs a name.
    private mutating func applyAdvisors(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var advisors = self.advisors
        func change(_ advisor: inout AdvisorSpec, _ entry: inout XMLFields) throws(FormatError) {
            if let role = try entry.shortText("role") { advisor.role = role }
            if let introduction = try entry.speech("introduction") { advisor.introduction = introduction }
            if let portrait = try Self.artFile(&entry, "portrait", folder) { advisor.portrait = portrait }
            try Self.addOpinions(to: &advisor, &entry)
            try Self.addAsides(to: &advisor, &entry)
        }
        // Each department has one advisor, so whoever is given one takes it from whoever had it.
        func give(_ departments: Set<AdvisorDepartment>, to id: String) {
            for index in advisors.indices {
                if advisors[index].id == id { advisors[index].departments.formUnion(departments) } else { advisors[index].departments.subtract(departments) }
            }
        }
        func id(_ entry: inout XMLFields) throws(FormatError) -> String { AdvisorSpec.currentID(try Self.id(&entry)) }
        try Self.each(entries, ids: id) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let name = try Self.name(&entry), departments = try Self.departments(&entry)
            if let index = advisors.firstIndex(where: { $0.id == id }) {
                if let name { advisors[index].name = name }
                try change(&advisors[index], &entry)
                give(departments, to: id)
                return
            }
            guard let name else { throw FormatError("\(entry.at("id")): '\(id)' isn't an advisor yet. A new one needs a name.") }
            guard advisors.count < SpecFormat.maxAdvisors else {
                throw FormatError("\(entry.at("id")): '\(id)' would be advisor \(advisors.count + 1); the most is \(SpecFormat.maxAdvisors).")
            }
            var advisor = AdvisorSpec(id: id, name: name)
            try change(&advisor, &entry)
            advisors.append(advisor)
            give(departments, to: id)
        }
        self.advisors = advisors
    }

    private static func departments(_ entry: inout XMLFields) throws(FormatError) -> Set<AdvisorDepartment> {
        var departments = Set<AdvisorDepartment>()
        for name in entry.strings("departments") ?? [] {
            guard let department = AdvisorDepartment(rawValue: name) else { throw FormatError("\(entry.at("departments")): \(notADepartment(name))") }
            departments.insert(department)
        }
        return departments
    }

    private static func notADepartment(_ name: String) -> String {
        "'\(name)' is not one of \(AdvisorDepartment.allCases.map(\.rawValue).joined(separator: ", "))."
    }

    // An opinion replaces the one there on the same ordinance and leaves the rest, so mods can each
    // give an advisor words on an ordinance of their own. The ordinance needn't be there, as it may
    // be another mod's.
    private static func addOpinions(to advisor: inout AdvisorSpec, _ entry: inout XMLFields) throws(FormatError) {
        var seen = Set<String?>()
        for var each in try entry.entries("opinions", of: "opinion") ?? [] {
            let ordinance = try each.string("on").map { (id: String) throws(FormatError) in try opinionId(id, at: each.at("on")) }
            guard seen.insert(ordinance).inserted else { throw FormatError("\(each.path): '\(ordinance ?? "any other")' is given twice.") }
            each.finish()
            let words = try SpecFormat.speech(each.tag.text, at: each.path)
            try advisor.think(words, of: ordinance, at: each.path)
        }
    }

    private static func addAsides(to advisor: inout AdvisorSpec, _ entry: inout XMLFields) throws(FormatError) {
        var seen = Set<String>()
        for var each in try entry.entries("asides", of: "aside") ?? [] {
            let id = try id(&each)
            guard seen.insert(id).inserted else { throw FormatError("\(each.path): '\(id)' is given twice.") }
            each.finish()
            try advisor.mention(try SpecFormat.speech(each.tag.text, at: each.path), as: id, at: each.path)
        }
    }

    private static func names(of departments: Set<AdvisorDepartment>) -> String? {
        departments.isEmpty ? nil : AdvisorDepartment.allCases.filter(departments.contains).map(\.rawValue).joined(separator: " ")
    }

    /// What an opinion can be of: an ordinance, a tax cut, or a building's deal.
    static func opinionId(_ id: String, at place: String) throws(FormatError) -> String {
        Petition.buildingID(ofDeal: id) == nil ? try validId(id, at: place) : id
    }

    // A topic the definitions have is changed by what an entry gives, as when it goes to another
    // advisor. One they don't is added, and needs a department or an advisor, a condition, and its
    // words, as the game has none for it.
    private mutating func applyTopics(_ entries: [XMLFields]) throws(FormatError) {
        var topics = advisorTopics
        let advisors = self.advisors
        func runner(of department: AdvisorDepartment) -> String? { advisors.first { $0.departments.contains(department) }?.id }
        try Self.each(entries, ids: Self.id) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let owner = try Self.topicOwner(&entry, among: advisors)
            if let department = owner?.department, runner(of: department) == nil {
                throw FormatError("\(entry.at("department")): no advisor has '\(department.rawValue)'.")
            }
            let when: (condition: CityCondition, limit: ConditionLimit)? = if entry.has("when") { try Self.condition(&entry) } else { nil }
            let people = try entry.int("people", in: 0...SpecFormat.maxPetitionPopulation)
            let words = try Self.words(&entry)
            guard when != nil || !(entry.has("above") || entry.has("below") || entry.has("is")) else {
                throw FormatError("\(entry.at("when")): is required with above, below, or is.")
            }
            if let index = topics.firstIndex(where: { $0.id == id }) {
                if let owner {
                    topics[index].department = owner.department
                    if let advisor = owner.advisor { topics[index].advisor = advisor }
                }
                if let when { (topics[index].condition, topics[index].limit) = when }
                if let people { topics[index].people = people }
                if let words { topics[index].words = words }
                return
            }
            guard let owner, let when, let words else {
                throw FormatError("\(entry.at("id")): '\(id)' isn't a topic yet. A new one needs a department or an advisor, a when, a headline, and advice.")
            }
            guard topics.count < SpecFormat.maxAdvisorTopics else {
                throw FormatError("\(entry.at("id")): '\(id)' would be topic \(topics.count + 1); the most is \(SpecFormat.maxAdvisorTopics).")
            }
            topics.append(
                AdvisorTopic(id: id, advisor: owner.advisor ?? "", department: owner.department, condition: when.condition, limit: when.limit, people: people ?? 0, words: words))
        }
        // A department may have changed hands, here or in an <advisor>.
        for index in topics.indices {
            if let advisor = topics[index].department.flatMap(runner) { topics[index].advisor = advisor }
        }
        advisorTopics = topics
    }

    // Whose an entry says a topic is, or nil when it doesn't. Each attribute takes the other's names after
    // its own. The department counts when there are both: the advisor is then for versions before
    // departments, which ignore them.
    private static func topicOwner(_ entry: inout XMLFields, among advisors: [AdvisorSpec]) throws(FormatError) -> (department: AdvisorDepartment?, advisor: String?)? {
        func advisor(_ name: String) -> String? { advisors.first { $0.id == AdvisorSpec.currentID(name) }?.id }
        let department = entry.string("department"), named = entry.string("advisor")
        if let department {
            if let known = AdvisorDepartment(rawValue: department) { return (known, nil) }
            guard let advisor = advisor(department) else { throw FormatError("\(entry.at("department")): \(notADepartment(department))") }
            return (nil, advisor)
        }
        guard let named else { return nil }
        if let advisor = advisor(named) { return (nil, advisor) }
        guard let known = AdvisorDepartment(rawValue: named) else { throw FormatError("\(entry.at("advisor")): '\(named)' isn't an advisor or a department.") }
        return (known, nil)
    }

    // A petitioner the definitions have is changed by what an entry gives. One they don't is added,
    // and needs a name. One with no issue brings only the deals that name them.
    private mutating func applyPetitioners(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var petitioners = self.petitioners
        func change(_ petitioner: inout PetitionerSpec, _ entry: inout XMLFields) throws(FormatError) {
            if let group = try entry.shortText("group") { petitioner.group = group }
            if let plea = try entry.speech("plea") { petitioner.plea = plea }
            if let thanks = try entry.speech("thanks") { petitioner.thanks = thanks }
            if let grumble = try entry.speech("grumble") { petitioner.grumble = grumble }
            if let portrait = try Self.artFile(&entry, "portrait", folder) { petitioner.portrait = portrait }
        }
        try Self.each(entries, ids: Self.id) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let name = try Self.name(&entry)
            let issue = try entry.string("issue").map { (issue: String) throws(FormatError) in try Self.condition(named: issue, at: entry.at("issue")) }
            if let index = petitioners.firstIndex(where: { $0.id == id }) {
                if let name { petitioners[index].name = name }
                if let issue { petitioners[index].issue = issue }
                try change(&petitioners[index], &entry)
                return
            }
            guard let name else {
                throw FormatError("\(entry.at("id")): '\(id)' isn't a petitioner yet. A new one needs a name.")
            }
            guard petitioners.count < SpecFormat.maxPetitioners else {
                throw FormatError("\(entry.at("id")): '\(id)' would be petitioner \(petitioners.count + 1); the most is \(SpecFormat.maxPetitioners).")
            }
            var petitioner = PetitionerSpec(id: id, name: name, issue: issue)
            try change(&petitioner, &entry)
            petitioners.append(petitioner)
        }
        self.petitioners = petitioners
    }

    // A neighbour the definitions have is changed by what an entry gives. One they don't is added, and needs a name.
    private mutating func applyNeighbours(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var neighbours = self.neighbours
        func change(_ neighbour: inout NeighbourSpec, _ entry: inout XMLFields) throws(FormatError) {
            if let mayor = try entry.shortText("mayor") { neighbour.mayor = mayor }
            if let portrait = try Self.artFile(&entry, "portrait", folder) { neighbour.portrait = portrait }
            if let pays = try entry.int("pays", in: NeighbourSpec.prices) { neighbour.pays = pays }
            if let charges = try entry.int("charges", in: NeighbourSpec.prices) { neighbour.charges = charges }
            if let years = try entry.int("grudgeYears", in: NeighbourSpec.grudges) { neighbour.grudgeYears = years }
            if let greeting = try entry.speech("greeting") { neighbour.greeting = greeting }
            if let grudge = try entry.speech("grudge") { neighbour.grudge = grudge }
        }
        try Self.each(entries, ids: Self.id) { (entry: inout XMLFields, id: String) throws(FormatError) in
            let place = entry.at("name")
            let name = try Self.name(&entry).map { (name: String) throws(FormatError) in try SpecFormat.townName(name, at: place) }
            if let index = neighbours.firstIndex(where: { $0.id == id }) {
                if let name { neighbours[index].name = name }
                try change(&neighbours[index], &entry)
                return
            }
            guard let name else { throw FormatError("\(entry.at("id")): '\(id)' isn't a neighbour yet. A new one needs a name.") }
            guard neighbours.count < SpecFormat.maxNeighbours else {
                throw FormatError("\(entry.at("id")): '\(id)' would be neighbour \(neighbours.count + 1); the most is \(SpecFormat.maxNeighbours).")
            }
            var neighbour = NeighbourSpec(id: id, name: name)
            try change(&neighbour, &entry)
            neighbours.append(neighbour)
        }
        self.neighbours = neighbours
    }

    // A headline opens into advice, so neither is any use without the other.
    private static func words(_ entry: inout XMLFields) throws(FormatError) -> AdvisorTopic.Words? {
        switch (try entry.lineOfText("headline"), try entry.speech("advice")) {
        case (let headline?, let advice?): return AdvisorTopic.Words(headline: headline, advice: advice)
        case (nil, nil): return nil
        default: throw FormatError("\(entry.path): needs its headline and its advice together.")
        }
    }

    private static func category(_ entry: inout XMLFields) throws(FormatError) -> OrdinanceCategory? {
        guard let name = entry.string("category") else { return nil }
        guard let category = OrdinanceCategory(rawValue: name) else {
            throw FormatError("\(entry.at("category")): '\(name)' is not one of \(OrdinanceCategory.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        return category
    }

    // A given petition, an ordinance's or a tax cut's, replaces the whole. Nil when an entry has none,
    // which leaves it as it is, and a nil one inside when it says nobody asks.
    private static func petition(_ entry: inout XMLFields, _ element: String = "petition") throws(FormatError) -> PetitionSpec?? {
        guard var fields = try entry.object(element) else { return nil }
        let name = try fields.requiredString("when")
        if name == SpecFormat.noPetition {
            fields.finish()
            return .some(nil)
        }
        let (condition, limit) = try Self.condition(&fields, or: [SpecFormat.noPetition])
        let priority = try fields.int("priority", in: PetitionSpec.priorities) ?? PetitionSpec.usualPriority
        fields.finish()
        let headline = fields.tag.text.isEmpty ? nil : try SpecFormat.line(fields.tag.text, atMost: SpecFormat.maxLineLength, at: fields.path)
        return PetitionSpec(condition: condition, limit: limit, priority: priority, headline: headline)
    }

    // A condition and how far it has to go. `others` are words `when` takes besides, for what to say
    // of one it doesn't.
    static func condition(_ fields: inout XMLFields, or others: [String] = []) throws(FormatError) -> (condition: CityCondition, limit: ConditionLimit) {
        let name = try fields.requiredString("when")
        let condition = try Self.condition(named: name, or: others, at: fields.at("when"))
        return (condition, try limit(&fields, of: condition))
    }

    private static func condition(named name: String, or others: [String] = [], at place: String) throws(FormatError) -> CityCondition {
        guard let condition = CityCondition(rawValue: name) else {
            let names = CityCondition.names + others
            throw FormatError("\(place): '\(name)' is not one of \(names.joined(separator: ", ")).")
        }
        return condition
    }

    private static func limit(_ fields: inout XMLFields, of condition: CityCondition) throws(FormatError) -> ConditionLimit {
        guard let range = condition.range else {
            guard fields.string("above") == nil, fields.string("below") == nil, fields.string("is") == nil else {
                throw FormatError("\(fields.path): \(condition.rawValue) takes no above, below, or is.")
            }
            return .isSo
        }
        let above = try fields.int("above", in: range)
        let below = try fields.int("below", in: range)
        let numbers = try fields.ints("is", in: range)
        switch (above, below, numbers) {
        case (let above?, nil, nil): return .above(above)
        case (nil, let below?, nil): return .below(below)
        case (nil, nil, let numbers?):
            guard (1...SpecFormat.maxConditionNumbers).contains(numbers.count) else {
                throw FormatError("\(fields.at("is")): needs 1 to \(SpecFormat.maxConditionNumbers) numbers, not \(numbers.count).")
            }
            return .among(numbers)
        default: throw FormatError("\(fields.path): \(condition.rawValue) needs one of above, below, or is.")
        }
    }

    private static func ordinanceMoney(_ entry: inout XMLFields) throws(FormatError) -> Int? {
        try entry.int("money", in: -SpecFormat.maxOrdinanceMoney...SpecFormat.maxOrdinanceMoney)
    }

    // Given levels replace an ordinance's whole, and an empty <levels/> takes them away. So does new
    // money or effects with no levels beside them.
    private static func ordinanceLevels(_ entry: inout XMLFields) throws(FormatError) -> OrdinanceLevels?? {
        guard var fields = try entry.object("levels") else { return nil }
        let base = try fields.shortText("base")
        var others: [OrdinanceLevel] = []
        try each(fields.elements("level"), ids: Self.id) { (level: inout XMLFields, id: String) throws(FormatError) in
            guard id != SpecFormat.baseLevelID else { throw FormatError("\(level.at("id")): '\(id)' is what the first level goes by, so no other can have it.") }
            guard others.count < SpecFormat.maxOrdinanceLevels - 1 else {
                throw FormatError("\(level.at("id")): '\(id)' would be level \(others.count + 2); the most is \(SpecFormat.maxOrdinanceLevels), the ordinance's own among them.")
            }
            guard let name = try Self.name(&level) else { throw FormatError("\(level.at("name")): is required.") }
            others.append(OrdinanceLevel(id: id, name: name, money: try ordinanceMoney(&level), effects: try ordinanceEffects(&level)))
        }
        fields.finish()
        guard let base else {
            guard others.isEmpty else { throw FormatError("\(fields.at("base")): is required, to name the ordinance's own level.") }
            return .some(nil)
        }
        guard !others.isEmpty else { throw FormatError("\(fields.path): needs a level besides '\(base)'.") }
        return OrdinanceLevels(base: base, others: others)
    }

    // Given effects replace an ordinance's whole.
    private static func ordinanceEffects(_ entry: inout XMLFields) throws(FormatError) -> [OrdinanceEffect: Int]? {
        guard let items = try entry.entries("effects", of: "effect") else { return nil }
        var effects: [OrdinanceEffect: Int] = [:]
        for var each in items {
            let name = try each.requiredString("on")
            guard let effect = SpecFormat.ordinanceEffects.first(where: { $0.key == name })?.value else {
                throw FormatError("\(each.at("on")): '\(name)' is not one of \(SpecFormat.ordinanceEffects.map(\.key).joined(separator: ", ")).")
            }
            guard effects[effect] == nil else { throw FormatError("\(each.at("on")): '\(name)' is given twice.") }
            effects[effect] = try each.requiredInt("amount", in: SpecFormat.range(of: effect))
            each.finish()
        }
        return effects
    }

    // MARK: Writing

    /// These definitions as XML spec files with every value written out, but for zone types.
    func specFiles() -> [SpecFile] { specFiles(withNotes: true) }

    private func specFiles(withNotes: Bool) -> [SpecFile] {
        specTags(withNotes: withNotes).map { name, entries in
            SpecFile("\(name).xml", XMLTag("definitions", SchemaLinks.attributes(for: "definitions"), children: entries).document())
        }
    }

    private static let advisorsFile = "advisors"

    /// Every value but the zone types', by the kind of thing each is. `withNotes` is
    /// whether what mods say of places goes with them, and `art` gives the name a building's
    /// drawing or an advisor's portrait goes by, or nil to leave it out.
    func specTags(withNotes: Bool = true, art: (_ path: String) -> String? = { _ in nil }) -> [(file: String, entries: [XMLTag])] {
        func tags(_ notes: PlaceNotes) -> [XMLTag] { withNotes ? notes.tags : [] }
        return [
            ("zones", zones.values.sorted { $0.use < $1.use }.map { zone in
                XMLTag("zone", [("id", zone.id)] + Self.numbers(of: zone), children: tags(zone.notes))
            }),
            ("power", plants.values.sorted { $0.use < $1.use }.map { plant in
                XMLTag("plant", [("id", plant.id), ("name", plant.name), ("price", "\(plant.price)"), ("upkeep", "\(plant.upkeep)"), ("capacity", "\(plant.capacity)")], children: unlockTags(of: plant.use) + tags(plant.notes))
            }),
            ("services", services.values.sorted { $0.use < $1.use }.map { service in
                XMLTag("service", [
                    ("id", service.id), ("name", service.name), ("price", "\(service.price)"), ("upkeep", "\(service.upkeep)"),
                    ("strength", "\(service.strength)"), ("reach", "\(service.reach)"),
                ], children: unlockTags(of: service.use) + tags(service.notes))
            } + publicServices.map { service in
                XMLTag("publicService", [("id", service.id), ("name", service.name), ("expectedFrom", service.expectedFrom.map { "\($0)" })])
            }),
            ("facilities", facilities.values.sorted { $0.use < $1.use }.map { facility in
                XMLTag("facility", [
                    ("id", facility.id), ("name", facility.name), ("price", "\(facility.price)"), ("upkeep", "\(facility.upkeep)"),
                    ("demandCap", "\(facility.demandCap)"), ("pollution", "\(facility.pollution)"),
                ], children: [Self.influencesTag(facility.influences)] + unlockTags(of: facility.use) + tags(facility.notes))
            }),
            ("buildings", buildings.map { building in
                XMLTag("building", [
                    ("id", building.id), ("on", "\(building.standsOn)"), ("name", building.name), ("price", building.price.map { "\($0)" }),
                    ("money", "\(building.money)"), ("power", building.power > 0 ? "\(building.power)" : nil),
                ], children: [Self.influencesTag(building.influences)] + (building.provides.map { [Self.providesTag($0)] } ?? []) + [Self.dealTag(building.deal)] + unlockTags(building.id)
                    + (building.drawing.flatMap(art).map { [XMLTag("art", [("drawings", $0)])] } ?? []) + tags(building.notes))
            }),
            ("infrastructure", [
                infrastructureEntry("road", infrastructure.road, carries: infrastructure.roadCarriesPower),
                infrastructureEntry("bridge", infrastructure.bridge),
                infrastructureEntry("rail", infrastructure.rail, carries: infrastructure.railCarriesPower),
                infrastructureEntry("tunnel", infrastructure.tunnel),
                infrastructureEntry("powerLine", infrastructure.powerLine),
                infrastructureEntry("underwaterPowerLine", infrastructure.underwaterPowerLine),
                infrastructureEntry("park", infrastructure.park, upkeep: infrastructure.parkUpkeep),
                infrastructureEntry("bulldozer", infrastructure.bulldozer),
                infrastructureEntry("clearing", infrastructure.clearing),
            ].map { entry in
                var entry = entry
                entry.children = tags(entry["id"].flatMap { infrastructure.notes[$0] } ?? PlaceNotes())
                return entry
            }),
            ("ordinances", ordinances.map { ordinance in
                XMLTag("ordinance", [("id", ordinance.id), ("name", ordinance.name), ("category", ordinance.category.rawValue), ("money", "\(ordinance.money)")], children: [
                    Self.effectsTag(ordinance.effects),
                    Self.petitionTag(ordinance.petition),
                ] + (ordinance.levels.map { [Self.levelsTag($0)] } ?? []) + (ordinance.description.map { [XMLTag("description", text: $0)] } ?? []))
            }),
            (Self.advisorsFile, advisors.map { advisor in
                XMLTag(
                    "advisor", [("id", advisor.id), ("name", advisor.name), ("role", advisor.role), ("portrait", advisor.portrait.flatMap(art)), ("departments", Self.names(of: advisor.departments))],
                    children: (advisor.introduction.map { [XMLTag("introduction", text: $0)] } ?? []) + (advisor.opinions.isEmpty ? [] : [
                        XMLTag("opinions", children: advisor.opinions.map { XMLTag("opinion", [("on", $0.ordinance)], text: $0.words) })
                    ]) + (advisor.asides.isEmpty ? [] : [
                        XMLTag("asides", children: advisor.asides.map { XMLTag("aside", [("id", $0.id)], text: $0.words) })
                    ]))
            } + advisorTopics.map { topic in
                XMLTag("topic", [("id", topic.id), ("advisor", topic.advisor), ("department", topic.department?.rawValue), ("when", topic.condition.rawValue), Self.attribute(of: topic.limit), ("people", "\(topic.people)")], children: topic.words.map {
                    [XMLTag("headline", text: $0.headline), XMLTag("advice", text: $0.advice)]
                } ?? [])
            } + petitioners.map { petitioner in
                XMLTag(
                    "petitioner",
                    [("id", petitioner.id), ("name", petitioner.name), ("group", petitioner.group), ("issue", petitioner.issue?.rawValue), ("portrait", petitioner.portrait.flatMap(art))],
                    children: [("plea", petitioner.plea), ("thanks", petitioner.thanks), ("grumble", petitioner.grumble)].compactMap { name, words in
                        words.map { XMLTag(name, text: $0) }
                    })
            }),
            ("neighbours", neighbours.map { neighbour in
                // The mayor changes nothing in the city, as what mods say of places doesn't.
                XMLTag("neighbour", [
                    ("id", neighbour.id), ("name", neighbour.name), ("mayor", withNotes ? neighbour.mayor : nil), ("portrait", neighbour.portrait.flatMap(art)),
                    ("pays", "\(neighbour.pays)"), ("charges", "\(neighbour.charges)"), ("grudgeYears", "\(neighbour.grudgeYears)"),
                ], children: !withNotes ? [] : [("greeting", neighbour.greeting), ("grudge", neighbour.grudge)].compactMap { name, words in
                    words.map { XMLTag(name, text: $0) }
                })
            }),
            ("economy", [XMLTag("economy", [("startingFunds", "\(economy.startingFunds)"), ("taxRate", "\(economy.taxRate)")], children: [Self.petitionTag(economy.taxCut, "taxCut")] + economy.lenders.map { lender in
                XMLTag("lender", [("id", lender.id), ("name", lender.name), ("amount", "\(lender.amount)"), ("interest", "\(lender.interest)"), ("years", "\(lender.years)")])
            } + economy.growthCash.map { XMLTag("growthCash", [("people", "\($0.people)"), ("money", "\($0.money)")]) }
                + (economy.grant.map { [XMLTag("grant", [("rating", "\($0.rating)"), ("money", "\($0.money)")])] } ?? []))]),
        ]
    }

    /// A number two computers share when a city would run on the same numbers on both: the
    /// definitions, their zone types, and the mods they came from. Images, what
    /// mods say of places, the advisors, the petitioners, and the neighbours' mayors aren't in it, as they change nothing in the city.
    public func checksum() -> UInt64 {
        var hash = FNV1a()
        func add(_ text: String) {
            for byte in text.utf8 { hash.add(byte) }
            hash.add(0)
        }
        for file in specFiles(withNotes: false) where file.name != "\(Self.advisorsFile).xml" { add(file.text) }
        for type in zoneTypes.values.sorted(by: { $0.id < $1.id }) {
            add(type.id)
            add(type.name)
            for number in [type.use.rawValue, type.price, type.valueClasses, type.houses] + type.populations + type.tripsTo.map(\.rawValue) { add(String(number)) }
        }
        for mod in mods { add("\(mod.id) \(mod.version ?? "")") }
        return hash.value
    }

    private static func influencesTag(_ influences: [InfluenceSpec]) -> XMLTag {
        XMLTag("influences", children: influences.map { influence in
            XMLTag("influence", [
                ("effect", SpecFormat.name(influence.effect)), ("strength", "\(influence.strength)"), ("reach", "\(influence.reach)"),
            ])
        })
    }

    private static func providesTag(_ provided: ProvidedService) -> XMLTag {
        XMLTag("provides", [("service", provided.service), ("strength", "\(provided.strength)"), ("reach", "\(provided.reach)")])
    }

    private static func effectsTag(_ effects: [OrdinanceEffect: Int]) -> XMLTag {
        XMLTag("effects", children: SpecFormat.ordinanceEffects.compactMap { pair in
            effects[pair.value].map { XMLTag("effect", [("on", pair.key), ("amount", "\($0)")]) }
        })
    }

    private static func levelsTag(_ levels: OrdinanceLevels) -> XMLTag {
        XMLTag("levels", [("base", levels.base)], children: levels.others.map { level in
            XMLTag("level", [("id", level.id), ("name", level.name), ("money", level.money.map { "\($0)" })], children: level.effects.map { [effectsTag($0)] } ?? [])
        })
    }

    private static func petitionTag(_ petition: PetitionSpec?, _ element: String = "petition") -> XMLTag {
        guard let petition else { return XMLTag(element, [("when", SpecFormat.noPetition)]) }
        return XMLTag(element, [("when", petition.condition.rawValue), attribute(of: petition.limit), ("priority", "\(petition.priority)")], text: petition.headline ?? "")
    }

    private static func dealTag(_ deal: DealSpec?) -> XMLTag {
        XMLTag("deal", [("petitioner", deal?.petitioner), ("fee", "\(deal?.fee ?? 0)"), ("rating", (deal?.rating ?? 0) == 0 ? nil : deal.map { "\($0.rating)" })], children: [petitionTag(deal?.petition)])
    }

    // Left out for what nothing locks, so rules without locks read as they did before there were any.
    private func unlockTags(_ name: String) -> [XMLTag] {
        guard let unlock = unlocks[name] else { return [] }
        func attributes(_ need: UnlockSpec.Need) -> [(String, String?)] { [("when", need.condition.rawValue), Self.attribute(of: need.limit)] }
        return [XMLTag("unlock", attributes(unlock.needs[0]) + [("months", "\(unlock.months)"), ("plate", unlock.plate), ("reward", unlock.isReward ? "true" : nil)], children: unlock.needs.dropFirst().map { XMLTag("and", attributes($0)) })]
    }

    private func unlockTags(of use: TileUse) -> [XMLTag] { UnlockSpec.name(of: use).map(unlockTags) ?? [] }

    static func attribute(of limit: ConditionLimit) -> (String, String?) {
        switch limit {
        case .isSo: ("above", nil)
        case .above(let number): ("above", "\(number)")
        case .below(let number): ("below", "\(number)")
        case .among(let numbers): ("is", numbers.map(String.init).joined(separator: " "))
        }
    }

    private func infrastructureEntry(_ id: String, _ price: Int, upkeep: Int? = nil, carries: Bool? = nil) -> XMLTag {
        XMLTag("infrastructure", [("id", id), ("price", "\(price)"), ("upkeep", upkeep.map { "\($0)" }), ("carriesPower", carries.map { "\($0)" })])
    }
}

extension XMLFields {
    /// The text of an element inside this one, on one line.
    mutating func lineOfText(_ key: String) throws(FormatError) -> String? {
        guard let element = try object(key) else { return nil }
        element.finish()
        return try SpecFormat.line(element.tag.text, atMost: SpecFormat.maxLineLength, at: element.path)
    }

    /// What an advisor says, inside an element of its own.
    mutating func speech(_ key: String) throws(FormatError) -> String? {
        guard let element = try object(key) else { return nil }
        element.finish()
        return try SpecFormat.speech(element.tag.text, at: element.path)
    }

    /// A name, or something else as short.
    mutating func shortText(_ key: String) throws(FormatError) -> String? {
        guard let text = string(key)?.trimmingWhitespace else { return nil }
        guard (1...SpecFormat.maxNameLength).contains(text.count) else {
            throw FormatError("\(at(key)): needs 1 to \(SpecFormat.maxNameLength) characters, not \(text.count).")
        }
        return text
    }
}

extension URL {
    /// The file a path names inside this folder or one within it, or nil for a path that's empty,
    /// starts at the root, or climbs out, so a file people share can't name one it shouldn't.
    func file(within path: String) -> URL? {
        guard !path.trimmingWhitespace.isEmpty, !path.hasPrefix("/"), !path.contains("\\") else { return nil }
        // Worked out from the path alone, since asking the disk gives one answer for a file that's
        // there and another for one that isn't.
        var parts: [Substring] = []
        for part in path.split(separator: "/") where part != "." {
            if part != ".." {
                parts.append(part)
            } else if parts.popLast() == nil {
                return nil
            }
        }
        return parts.isEmpty ? nil : parts.reduce(standardizedFileURL) { $0.appendingPathComponent(String($1)) }
    }
}

/// Where the formats' schemas are published, for a file to name its own.
public enum SchemaLinks {
    public static let base = "https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/"
}
