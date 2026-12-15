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
/// hold them: XML, `definitions` version 1, or JSON, format 2.x, which is read until the network
/// update but no longer written. Each file lists only what it changes, and is checked whole before
/// anything is used.
public enum SpecFormat {
    /// The JSON format's version.
    public static let version = FormatVersion(2, 2)
    public static let maxFileBytes = 1024 * 1024
    /// The JSON files, each named for what it holds. An XML file may have any name.
    public static let fileNames = ["zones.json", "power.json", "services.json", "facilities.json", "infrastructure.json", "economy.json", "ordinances.json"]

    public static let maxStrength = 1000
    public static let maxReach = 8
    public static let maxPrice = 1_000_000
    public static let maxPopulation = 100_000
    public static let maxCapacity = 1_000_000
    public static let maxInfluence = 255
    public static let maxOrdinanceMoney = 1000
    static let maxNameLength = 80
    static let maxVersionLength = 32
    static let maxDescriptionLength = 500

    // From 2.1, facilities have influences, and roads and rail say whether they carry power;
    // from 2.2, ordinances.
    static let influencesSince = FormatVersion(2, 1)
    static let carriesPowerSince = FormatVersion(2, 1)
    static let ordinancesSince = FormatVersion(2, 2)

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

    static func name(_ effect: InfluenceEffect) -> String { influenceEffects.first { $0.value == effect }!.key }
    static func name(_ effect: OrdinanceEffect) -> String { ordinanceEffects.first { $0.value == effect }!.key }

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

    /// Whether an id can name a mod or a scenario: lowercase letters, digits, and single hyphens.
    public static func isValidId(_ id: String) -> Bool {
        guard (1...64).contains(id.utf8.count) else { return false }
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        return parts.allSatisfy { part in !part.isEmpty && part.utf8.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) } }
    }
}

extension CityDefinitions {
    /// These definitions with spec files applied in order, each change on top of the last. The
    /// files are checked whole: the first problem refuses them all, saying which file and where.
    /// Zone types' art is named by its path within `folder`, the mod's own.
    public func applying(_ files: [SpecFile], folder: URL? = nil) throws(FormatError) -> CityDefinitions {
        var result = self
        for file in files {
            do throws(FormatError) {
                try result.apply(file, folder: folder)
            } catch {
                throw FormatError("\(file.name): \(error.message)")
            }
        }
        return result
    }

    private mutating func apply(_ file: SpecFile, folder: URL?) throws(FormatError) {
        guard file.text.utf8.count <= SpecFormat.maxFileBytes else {
            throw FormatError("the file is \(file.text.utf8.count) bytes; the most is \(SpecFormat.maxFileBytes).")
        }
        if file.name.lowercased().hasSuffix(".xml") {
            let ignored = IgnoredParts()
            var root = try XMLFields.root(XMLTag.parse(file.text), "definitions", ignored: ignored)
            try apply(&root, folder: folder)
            ignored.log(folder.map { "\($0.lastPathComponent)/\(file.name)" } ?? file.name)
        } else {
            try applyJSON(file)
        }
    }

    /// Applies a `<definitions>` element: a mod's file, or the one inside a scenario.
    mutating func apply(_ root: inout XMLFields, folder: URL?) throws(FormatError) {
        let version = SpecFormat.version
        try applyZones(root.elements("zone"))
        // After the zones, so a zone type takes its core zone's values as this file leaves them.
        try applyZoneTypes(root.elements("zoneType"), folder: folder)
        try applyPlants(root.elements("plant"))
        try applyServices(root.elements("service"))
        try applyFacilities(root.elements("facility"), version)
        try applyInfrastructure(root.elements("infrastructure"), version)
        try applyOrdinances(root.elements("ordinance"))
        if var economy = try root.object("economy") {
            try applyEconomy(&economy)
            try economy.finish(noun: "")
        }
        try root.finish(noun: "")
    }

    private mutating func applyJSON(_ file: SpecFile) throws(FormatError) {
        var fields = try JSONFields(JSON.parse(file.text), at: "")
        let version = try FormatVersion.read(&fields, reader: SpecFormat.version)
        let kind = file.name.split(separator: "/").last.map { $0.lowercased() } ?? ""
        switch kind {
        case "zones.json": try applyZones(fields.entries("zones", of: "zone") ?? [])
        case "power.json": try applyPlants(fields.entries("plants", of: "plant") ?? [])
        case "services.json": try applyServices(fields.entries("services", of: "service") ?? [])
        case "facilities.json": try applyFacilities(fields.entries("facilities", of: "facility") ?? [], version)
        case "infrastructure.json": try applyInfrastructure(fields.entries("infrastructure", of: "infrastructure") ?? [], version)
        case "economy.json": try applyEconomy(&fields)
        case "ordinances.json":
            guard version >= SpecFormat.ordinancesSince else {
                throw FormatError("is from format \(SpecFormat.ordinancesSince); this file is \(version).")
            }
            try applyOrdinances(fields.entries("ordinances", of: "ordinance") ?? [])
        default:
            throw FormatError("isn't a spec file; spec files are \(SpecFormat.fileNames.joined(separator: ", ")).")
        }
        try fields.finish(noun: "definitions have")
    }

    // Each entry names what it changes by id, once a file.
    private static func each<F: FieldSource, Key: Hashable>(
        _ entries: [F], ids: (inout F) throws(FormatError) -> Key, change: (inout F, Key) throws(FormatError) -> Void
    ) throws(FormatError) {
        var seen = Set<Key>()
        for var entry in entries {
            let key = try ids(&entry)
            guard seen.insert(key).inserted else {
                throw FormatError("\(entry.at("id")): '\((try? entry.string("id")) ?? "")' is defined twice.")
            }
            try change(&entry, key)
            try entry.finish(noun: "definitions have")
        }
    }

    private static func use<F: FieldSource>(_ entry: inout F, in ids: KeyValuePairs<String, TileUse>) throws(FormatError) -> TileUse {
        let id = try entry.requiredString("id")
        guard let use = ids.first(where: { $0.key == id })?.value else {
            throw FormatError("\(entry.at("id")): '\(id)' is not one of \(ids.map(\.key).joined(separator: ", ")).")
        }
        return use
    }

    private static func name<F: FieldSource>(_ entry: inout F) throws(FormatError) -> String? {
        guard let text = try entry.string("name") else { return nil }
        let name = text.trimmingWhitespace
        guard (1...SpecFormat.maxNameLength).contains(name.count) else {
            throw FormatError("\(entry.at("name")): needs 1 to \(SpecFormat.maxNameLength) characters, not \(name.count).")
        }
        return name
    }

    private static func price<F: FieldSource>(_ entry: inout F, _ key: String = "price") throws(FormatError) -> Int? {
        try entry.int(key, in: 0...SpecFormat.maxPrice)
    }

    private mutating func applyZones<F: FieldSource>(_ entries: [F]) throws(FormatError) {
        var zones = self.zones
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) in try Self.use(&entry, in: SpecFormat.zoneIds) }) {
            (entry: inout F, use: TileUse) throws(FormatError) in
            try Self.change(&zones[use]!, &entry)
        }
        self.zones = zones
    }

    // A zone or a zone type's name and numbers, each changed only when the entry gives it.
    private static func change<F: FieldSource>(_ zone: inout ZoneSpec, _ entry: inout F) throws(FormatError) {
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
        if let trips = try entry.strings("trips") {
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
    }

    // Each zone type starts as its core zone and changes what it lists. One with the id of a zone
    // type an earlier file added takes its place whole.
    private mutating func applyZoneTypes(_ entries: [XMLFields], folder: URL?) throws(FormatError) {
        var types: [ZoneSpec] = []
        let zones = self.zones
        try Self.each(entries, ids: { (entry: inout XMLFields) throws(FormatError) -> String in
            let id = try entry.requiredString("id")
            guard SpecFormat.isValidId(id) else {
                throw FormatError("\(entry.at("id")): '\(id)' needs to be lowercase letters, digits, and single hyphens.")
            }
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
            guard entry.has("name") else { throw FormatError("\(entry.at("name")): is required.") }
            try Self.change(&type, &entry)
            if var art = try entry.object("art") {
                type.drawings = try Self.artFile(&art, "drawings", folder)
                type.icon = try Self.artFile(&art, "icon", folder)
                type.selectedIcon = try Self.artFile(&art, "selectedIcon", folder)
                guard type.selectedIcon == nil || type.icon != nil else {
                    throw FormatError("\(art.at("selectedIcon")): needs an icon to go with it.")
                }
                try art.finish(noun: "")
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

    private mutating func applyPlants<F: FieldSource>(_ entries: [F]) throws(FormatError) {
        var plants = self.plants
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) in try Self.use(&entry, in: SpecFormat.plantIds) }) {
            (entry: inout F, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { plants[use]!.name = name }
            if let price = try Self.price(&entry) { plants[use]!.price = price }
            if let capacity = try entry.int("capacity", in: 1...SpecFormat.maxCapacity) { plants[use]!.capacity = capacity }
        }
        self.plants = plants
    }

    private mutating func applyServices<F: FieldSource>(_ entries: [F]) throws(FormatError) {
        var services = self.services
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) in try Self.use(&entry, in: SpecFormat.serviceIds) }) {
            (entry: inout F, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { services[use]!.name = name }
            if let price = try Self.price(&entry) { services[use]!.price = price }
            if let upkeep = try Self.price(&entry, "upkeep") { services[use]!.upkeep = upkeep }
            if let strength = try entry.int("strength", in: 0...SpecFormat.maxStrength) { services[use]!.strength = strength }
            if let reach = try entry.int("reach", in: 0...SpecFormat.maxReach) { services[use]!.reach = reach }
        }
        self.services = services
    }

    private mutating func applyFacilities<F: FieldSource>(_ entries: [F], _ version: FormatVersion) throws(FormatError) {
        var facilities = self.facilities
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) in try Self.use(&entry, in: SpecFormat.facilityIds) }) {
            (entry: inout F, use: TileUse) throws(FormatError) in
            if let name = try Self.name(&entry) { facilities[use]!.name = name }
            if let price = try Self.price(&entry) { facilities[use]!.price = price }
            if let cap = try entry.int("demandCap", in: 0...SpecFormat.maxPopulation) { facilities[use]!.demandCap = cap }
            if let pollution = try entry.int("pollution", in: 0...CityMaps.mostPollution) { facilities[use]!.pollution = pollution }
            if let items = try entry.entries("influences", of: "influence") {
                // A facility's influences replace its own whole; an empty list clears them.
                let at = entry.at("influences")
                guard version >= SpecFormat.influencesSince else {
                    throw FormatError("\(at): is from format \(SpecFormat.influencesSince); this file is \(version).")
                }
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
                    try influence.finish(noun: "definitions have")
                    influences.append(InfluenceSpec(effect: effect, strength: strength, reach: reach))
                }
                facilities[use]!.influences = influences
            }
        }
        self.facilities = facilities
    }

    private mutating func applyInfrastructure<F: FieldSource>(_ entries: [F], _ version: FormatVersion) throws(FormatError) {
        var infrastructure = self.infrastructure
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) -> String in
            let id = try entry.requiredString("id")
            guard SpecFormat.infrastructureIds.contains(id) else {
                throw FormatError("\(entry.at("id")): '\(id)' is not one of \(SpecFormat.infrastructureIds.joined(separator: ", ")).")
            }
            return id
        }) { (entry: inout F, id: String) throws(FormatError) in
            let price = try Self.price(&entry)
            let carries = try entry.bool("carriesPower")
            guard price != nil || carries != nil else {
                throw FormatError("\(entry.path): needs a price\(id == "road" || id == "rail" ? " or carriesPower" : "").")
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
                guard version >= SpecFormat.carriesPowerSince else {
                    throw FormatError("\(entry.at("carriesPower")): is from format \(SpecFormat.carriesPowerSince); this file is \(version).")
                }
                switch id {
                case "road": infrastructure.roadCarriesPower = carries
                case "rail": infrastructure.railCarriesPower = carries
                default: throw FormatError("\(entry.at("carriesPower")): only road and rail may carry power this way, not \(id).")
                }
            }
        }
        self.infrastructure = infrastructure
    }

    private mutating func applyEconomy<F: FieldSource>(_ fields: inout F) throws(FormatError) {
        if let funds = try fields.int("startingFunds", in: 0...SpecFormat.maxPrice) { economy.startingFunds = funds }
        if let rate = try fields.int("taxRate", in: 0...CityBudget.maxTaxRate) { economy.taxRate = rate }
    }

    private mutating func applyOrdinances<F: FieldSource>(_ entries: [F]) throws(FormatError) {
        var ordinances = self.ordinances
        let known = CityDefinitions.base.ordinances.map(\.id)
        try Self.each(entries, ids: { (entry: inout F) throws(FormatError) -> String in
            let id = try entry.requiredString("id")
            guard known.contains(id) else {
                throw FormatError("\(entry.at("id")): '\(id)' is not one of \(known.joined(separator: ", ")).")
            }
            return id
        }) { (entry: inout F, id: String) throws(FormatError) in
            let index = ordinances.firstIndex { $0.id == id }!
            if let name = try Self.name(&entry) { ordinances[index].name = name }
            if let money = try entry.int("money", in: -SpecFormat.maxOrdinanceMoney...SpecFormat.maxOrdinanceMoney) {
                ordinances[index].money = money
            }
            if let items = try entry.entries("effects", of: "effect") {
                // Given effects replace the ordinance's whole.
                var effects: [OrdinanceEffect: Int] = [:]
                for var each in items {
                    // `<effect on="crime">` reads better than `<effect effect="crime">`.
                    let key = each is XMLFields ? "on" : "effect"
                    let name = try each.requiredString(key)
                    guard let effect = SpecFormat.ordinanceEffects.first(where: { $0.key == name })?.value else {
                        throw FormatError("\(each.at(key)): '\(name)' is not one of \(SpecFormat.ordinanceEffects.map(\.key).joined(separator: ", ")).")
                    }
                    guard effects[effect] == nil else { throw FormatError("\(each.at(key)): '\(name)' is given twice.") }
                    effects[effect] = try each.requiredInt("amount", in: SpecFormat.range(of: effect))
                    try each.finish(noun: "definitions have")
                }
                ordinances[index].effects = effects
            }
        }
        self.ordinances = ordinances
    }

    // MARK: Writing

    /// The base game's definitions as XML spec files with every value written out, as the
    /// `common/` folder holds them. Zone types aren't the base game's, so they aren't written.
    public func specFiles() -> [SpecFile] {
        func file(_ name: String, _ entries: [XMLTag]) -> SpecFile {
            SpecFile("\(name).xml", XMLTag("definitions", SchemaLinks.attributes(for: "definitions"), children: entries).document())
        }
        func id(_ use: TileUse) -> String { SpecFormat.id(of: use)! }
        func words(_ numbers: [Int]) -> String { numbers.map(String.init).joined(separator: " ") }
        return [
            file("zones", zones.values.sorted { $0.use < $1.use }.map { zone in
                XMLTag("zone", [
                    ("id", zone.id), ("name", zone.name), ("price", "\(zone.price)"), ("populations", words(zone.populations)),
                    ("houses", "\(zone.houses)"), ("trips", zone.tripsTo.map(id).joined(separator: " ")),
                ])
            }),
            file("power", plants.values.sorted { $0.use < $1.use }.map { plant in
                XMLTag("plant", [("id", plant.id), ("name", plant.name), ("price", "\(plant.price)"), ("capacity", "\(plant.capacity)")])
            }),
            file("services", services.values.sorted { $0.use < $1.use }.map { service in
                XMLTag("service", [
                    ("id", service.id), ("name", service.name), ("price", "\(service.price)"), ("upkeep", "\(service.upkeep)"),
                    ("strength", "\(service.strength)"), ("reach", "\(service.reach)"),
                ])
            }),
            file("facilities", facilities.values.sorted { $0.use < $1.use }.map { facility in
                XMLTag("facility", [
                    ("id", facility.id), ("name", facility.name), ("price", "\(facility.price)"), ("demandCap", "\(facility.demandCap)"),
                    ("pollution", "\(facility.pollution)"),
                ], children: [XMLTag("influences", children: facility.influences.map { influence in
                    XMLTag("influence", [
                        ("effect", SpecFormat.name(influence.effect)), ("strength", "\(influence.strength)"), ("reach", "\(influence.reach)"),
                    ])
                })])
            }),
            file("infrastructure", [
                infrastructureEntry("road", infrastructure.road, carries: infrastructure.roadCarriesPower),
                infrastructureEntry("bridge", infrastructure.bridge),
                infrastructureEntry("rail", infrastructure.rail, carries: infrastructure.railCarriesPower),
                infrastructureEntry("tunnel", infrastructure.tunnel),
                infrastructureEntry("powerLine", infrastructure.powerLine),
                infrastructureEntry("underwaterPowerLine", infrastructure.underwaterPowerLine),
                infrastructureEntry("park", infrastructure.park),
                infrastructureEntry("bulldozer", infrastructure.bulldozer),
                infrastructureEntry("clearing", infrastructure.clearing),
            ]),
            file("ordinances", ordinances.map { ordinance in
                XMLTag("ordinance", [("id", ordinance.id), ("name", ordinance.name), ("money", "\(ordinance.money)")], children: [
                    XMLTag("effects", children: SpecFormat.ordinanceEffects.compactMap { pair in
                        ordinance.effects[pair.value].map { XMLTag("effect", [("on", pair.key), ("amount", "\($0)")]) }
                    })
                ])
            }),
            file("economy", [XMLTag("economy", [("startingFunds", "\(economy.startingFunds)"), ("taxRate", "\(economy.taxRate)")])]),
        ]
    }

    private func infrastructureEntry(_ id: String, _ price: Int, carries: Bool? = nil) -> XMLTag {
        XMLTag("infrastructure", [("id", id), ("price", "\(price)"), ("carriesPower", carries.map { "\($0)" })])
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

    public static func url(for name: String, version: FormatVersion) -> String { "\(base)\(name).v\(version).schema.json" }
}
